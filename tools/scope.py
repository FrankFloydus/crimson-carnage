"""Inspect Crimson's local Codex Desktop catalogs without starting an agent or MCP server."""

from __future__ import annotations

import argparse
from collections import Counter
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


class ScopeError(Exception):
    """Only raise diagnostics safe to show in a terminal."""


def desktop_cli() -> Path:
    # On Windows, looking up bare "codex" can select an npm shim first.
    for candidate in (os.environ.get("CODEX_APP_RUNTIME_CLI_PATH"), shutil.which("codex.exe")):
        if candidate:
            path = Path(candidate).resolve()
            if path.name.lower() == "codex.exe" and path.is_file():
                return path
    raise ScopeError("Codex Desktop codex.exe not found. Check PATH or CODEX_APP_RUNTIME_CLI_PATH.")


def capture(args, cwd: Path, env: dict[str, str]) -> subprocess.CompletedProcess:
    # Never stream command output. A prompt and even an MCP description may
    # contain private instructions, local paths, or credentials.
    try:
        return subprocess.run(
            args, cwd=cwd, env=env, stdin=subprocess.DEVNULL, capture_output=True,
            encoding="utf-8", errors="replace", timeout=45, shell=False,
        )
    except subprocess.TimeoutExpired:
        raise ScopeError("Local catalog inspection timed out.") from None
    except OSError:
        raise ScopeError("Could not run a required local executable or access the directory.") from None


def graph_registered(cli: Path, cwd: Path, env: dict[str, str]) -> bool:
    # 'get' reads effective configuration only. A CLI failure is not proof
    # that the server is absent outside the project.
    result = capture([cli, "mcp", "get", "cc_graph", "--json", "--disable", "hooks"], cwd, env)
    if result.returncode:
        if re.search(r"(?m)^(?:Error: )?No MCP server named ['\"]cc_graph['\"] found\.?\s*$", result.stderr):
            return False
        raise ScopeError("Cannot inspect cc_graph registration. Check project trust and Codex configuration.")
    entry = json.loads(result.stdout)
    if not isinstance(entry, dict) or entry.get("name") != "cc_graph":
        raise ScopeError("Unexpected Codex MCP schema.")
    if not entry.get("enabled"):
        raise ScopeError("cc_graph is registered but disabled. Check project trust and configuration.")
    return True


def catalog(items: list) -> tuple[Counter, list[tuple[str, Path]]]:
    """Read developer tool schemas and skill entries, never free-form mentions."""
    developer = [item for item in items if item.get("role") == "developer"]
    schemas = []
    sections = []
    for item in developer:
        if item.get("type") == "additional_tools":
            for entry in item.get("tools", []):
                for tool in entry.get("tools", [entry]):
                    if tool.get("name") == "spawn_agent":
                        schemas.append(tool["parameters"]["properties"])
        if item.get("type") == "message":
            for part in item.get("content", []):
                text = part.get("text", "")
                if re.search(r"(?m)^### Available skills\s*$", text):
                    sections.append(text.replace("\\", "/"))

    if len(schemas) != 1 or "message" not in schemas[0] or len(sections) != 1:
        raise ScopeError("Unsupported Codex catalogs. Check the Desktop CLI version and multi-agent settings.")
    # The agent_type field can be absent when no custom agents are installed.
    spec = schemas[0].get("agent_type", {}).get("description", "")
    if "agent_type" in schemas[0] and not spec:
        raise ScopeError("Codex did not describe the available agent types.")
    roles = Counter(re.findall(r"(?m)^(cc_\w+)(?=:\s*\{)", spec))

    roots, _, entries = sections[0].partition("### Available skills")
    aliases = dict(re.findall(r"(?m)^- [\x60](r\d+)[\x60] = [\x60]([^\x60]+)[\x60]", roots))
    skills = []
    for line in entries.splitlines():
        if line.startswith(("#", "</skills_instructions>")):
            break
        record = re.match(r"^- (cc-[a-z0-9-]+):", line)
        if not record:
            continue
        location = re.search(r"\(file: (.+?)\)\s*$", line)
        if not location:
            raise ScopeError("Cannot verify a cc- skill origin. Check the Desktop CLI catalog format.")
        full = location.group(1)
        prefix, _, suffix = full.partition("/")
        if prefix in aliases:
            full = aliases[prefix] + "/" + suffix
        skills.append((record.group(1), Path(full)))
    return roles, skills


def inspect(cli: Path, cwd: Path, env: dict[str, str], expected_roles: set[str],
            expected_skills: dict[str, Path], inside: bool) -> str:
    registered = graph_registered(cli, cwd, env)
    if inside and not registered:
        raise ScopeError("Missing cc_graph. This checkout may be untrusted. Check project trust and .codex/config.toml.")
    if not inside and registered:
        raise ScopeError("cc_graph is registered outside Crimson Carnage.")

    args = [cli, "debug", "prompt-input", "--disable", "hooks"]
    if registered:
        # Discovery needs no graph process. Never create an override for an
        # absent server, which would produce an incomplete configuration.
        args += ["-c", "mcp_servers.cc_graph.enabled=false"]
    result = capture(args, cwd, env)
    if result.returncode:
        raise ScopeError("Prompt inspection failed. Check project trust and Codex Desktop configuration.")
    roles, skills = catalog(json.loads(result.stdout))
    if inside:
        if roles != Counter(expected_roles):
            raise ScopeError("Missing, duplicate or unexpected cc_ agents. Check project trust and .codex/agents.")
        if Counter(name for name, _ in skills) != Counter(expected_skills.keys()):
            raise ScopeError("Missing, duplicate or unexpected cc- skills. Check project trust and .agents/skills.")
        if any(path != expected_skills[name] for name, path in skills):
            raise ScopeError("A cc- skill was resolved outside its expected local directory.")
    elif roles or skills:
        raise ScopeError("Crimson profiles are visible outside the checkout.")
    return f"{sum(roles.values())} agents, {len(skills)} skills, cc_graph {'enabled' if registered else 'absent'}"


def check(root: Path, outside: list[Path], env: dict[str, str]) -> None:
    root = root.resolve()
    git = capture(["git", "rev-parse", "--show-toplevel"], root, env)
    if git.returncode or Path(git.stdout.strip()).resolve() != root:
        raise ScopeError("Expected the Crimson Carnage Git root. Check the checkout and Git trust.")
    project = root / "project.godot"
    if not project.is_file() or not re.search(
        r'(?m)^config/name\s*=\s*"Crimson Carnage"\s*$', project.read_text(encoding="utf-8-sig")
    ):
        raise ScopeError("Expected Crimson Carnage in project.godot.")
    roles = {p.stem for p in (root / ".codex/agents").glob("cc_*.toml") if p.is_file()}
    skills = {p.parent.name: p for p in (root / ".agents/skills").glob("cc-*/SKILL.md") if p.is_file()}
    if not roles or not skills:
        raise ScopeError("Expected local cc_ agents and cc- skills.")
    cli = desktop_cli()
    targets = [("root", root, True), ("authoring", root / "authoring", True),
               ("gameplay", root / "gameplay", True), ("parent", root.parent, False)]
    targets.extend((f"outside {i}", p, False) for i, p in enumerate(outside, 1))
    for label, path, inside in targets:
        cwd = path.resolve()
        if not cwd.is_dir() or cwd.is_relative_to(root) != inside:
            raise ScopeError(f"{label} is missing or on the wrong side of the project boundary.")
        try:
            summary = inspect(cli, cwd, env, roles, skills, inside)
        except ScopeError as error:
            raise ScopeError(f"{label} - {error}") from None
        except (ValueError, KeyError, TypeError, AttributeError):
            raise ScopeError(f"{label} - unexpected Codex JSON. Check CLI compatibility.") from None
        print(f"PASS {label} - {summary}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--outside", type=Path, action="append", default=[],
                        help="additional directory outside the project to inspect, repeatable")
    parser.add_argument("--isolated", action="store_true",
                        help="simulate a trusted clone with a disposable CODEX_HOME")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    env = os.environ.copy()
    try:
        if args.isolated:
            with tempfile.TemporaryDirectory(prefix="cc-scope-") as home:
                env["CODEX_HOME"] = home
                key = json.dumps(str(root), ensure_ascii=False)
                (Path(home) / "config.toml").write_text(
                    f'[projects.{key}]\ntrust_level = "trusted"\n', encoding="utf-8"
                )
                check(root, args.outside, env)
        else:
            check(root, args.outside, env)
    except ScopeError as error:
        print(f"FAIL {error}", file=sys.stderr)
        return 1
    except (OSError, UnicodeError, RuntimeError):
        print("FAIL Cannot inspect local files or create the temporary home.", file=sys.stderr)
        return 1
    print("PASS Crimson Carnage Codex scope" + (" (isolated)" if args.isolated else ""))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
