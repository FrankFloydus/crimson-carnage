"""Small, project-scoped workbench. See docs/workflow.md."""
import argparse
from fnmatch import fnmatchcase
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

import cc_graph
import guides
import inventory

ROOT = Path(__file__).resolve().parents[1]
STATE = ROOT / ".codex/.local"
BEGIN = STATE / "begin.json"
REVIEW = STATE / "reviews.json"


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, encoding="utf-8", errors="strict").strip("\n")


def files(*args):
    return set(git(*args).split("\0")) - {""}


def changed(staged=False):
    args = ["diff", "--no-renames", "--name-only", "-z"]
    if staged:
        return files(*args, "--cached")
    return files(*args, "HEAD") | files("ls-files", "-z", "--others", "--exclude-standard")


def digest(root, file):
    path = root / file
    if path.is_symlink():
        raise ValueError(f"Check symbolic link manually: {file}")
    if not path.is_file():
        return "absent"
    data = path.read_bytes()
    if b"\0" not in data[:8000]:
        data = data.replace(b"\r\n", b"\n")
    return hashlib.sha256(data).hexdigest()


def read_json(path):
    return json.loads(path.read_text("utf-8")) if path.is_file() else {}


def save(path, data):
    STATE.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2), encoding="utf-8")
    tmp.replace(path)


def work():
    paths = changed()
    prior = read_json(BEGIN)
    if prior.get("head") == git("rev-parse", "HEAD") and prior.get("open"):
        old = prior["files"]
        return sorted(p for p in paths | old.keys() if p not in old or digest(ROOT, p) != old[p])
    return sorted(paths)


def refresh():
    if cc_graph.PY.exists():
        try:
            print(cc_graph.refresh())
        except (ValueError, subprocess.SubprocessError) as error:
            print("Graph refresh failed. Use lookup and inspect source.", str(error)[:200], file=sys.stderr)


def check(root):
    errors = list(guides.issues(root))
    if errors:
        raise ValueError("\n".join(errors[:12]) + f"\n{len(errors)} issue(s)")
    print("OK  profiles, skills, guides, generated pages and static Godot links")


def assess(root, paths, reasons=None, report=False):
    rules = guides.routes(root)
    affected = guides.affected(root, sorted(paths))
    reasons = reasons or {}
    unknown = set(reasons) - set(affected)
    if unknown:
        raise ValueError("Unmatched review domains: " + ", ".join(sorted(unknown)))
    receipts = read_json(REVIEW)
    missing = []
    for area, group in sorted(affected.items()):
        if area == "unmapped":
            missing.append("Add a tools/routes.json route for " + ", ".join(group[:4]))
            continue
        pages = rules[area]["guides"]
        edited = [p for p in paths if any(fnmatchcase(p, g) for g in pages) and (root / p).is_file()
                  and p not in group]
        if report:
            print(f"{area} ({len(group)}) -> {', '.join(pages)}")
            continue
        if edited:
            continue
        # A no-change decision applies only to these exact source and guide revisions.
        signed = set(group) | {f.relative_to(root).as_posix() for page in pages for f in root.glob(page)}
        signature = {p: digest(root, p) for p in sorted(signed)}
        if area in reasons:
            why = reasons[area].strip()
            if len(why) < 15:
                raise ValueError("Give a concrete explanation for " + area)
            receipts[area] = {"why": why, "files": signature}
        if receipts.get(area, {}).get("files") != signature:
            missing.append(f"{area}: review {', '.join(pages)} or run finish --review {area} \"reason\"")
    if missing:
        raise ValueError("\n".join(missing))
    if reasons:
        save(REVIEW, receipts)
    if not affected:
        print("No routed source changes.")


def staged():
    # A corrected but unstaged guide must never hide a broken commit.
    with tempfile.TemporaryDirectory(prefix="cc-index-") as tmp:
        snapshot = Path(tmp).resolve()
        git("checkout-index", "--all", "--prefix=" + snapshot.as_posix() + "/")
        check(snapshot)
        assess(snapshot, changed(staged=True))


def install_hook():
    current = subprocess.run(["git", "config", "--get", "core.hooksPath"], cwd=ROOT,
                             capture_output=True, text=True).stdout.strip()
    if current and current != ".githooks":
        raise ValueError("Existing hooks path preserved. Integrate python tools/cc.py staged manually.")
    if not current and (ROOT / ".git/hooks/pre-commit").is_file():
        raise ValueError("Existing pre-commit preserved. Chain python tools/cc.py staged manually.")
    git("config", "--local", "core.hooksPath", ".githooks")
    print("Pre-commit enabled for this checkout.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="cmd", required=True)
    for name in ("begin", "impact", "sync", "doctor", "check", "staged", "hook", "setup"):
        sub.add_parser(name)
    for name in ("lookup", "read"):
        sub.add_parser(name).add_argument("term")
    sub.add_parser("finish").add_argument("--review", nargs=2, action="append", default=[],
                                          metavar=("DOMAIN", "REASON"))
    g = sub.add_parser("graph")
    g.add_argument("op", choices=["search", "callers", "impact", "build", "update"])
    g.add_argument("term", nargs="?", default="")
    args = parser.parse_args()
    cmd = args.cmd
    if 'config/name="Crimson Carnage"' not in (ROOT / "project.godot").read_text("utf-8"):
        raise ValueError("Wrong project")
    if cmd == "read":
        print(guides.read(ROOT, args.term))
        return
    if cmd == "lookup":
        print("\n".join(inventory.lookup(ROOT, args.term)) or "No matches")
        return
    if cmd == "check":
        check(ROOT)
        return
    if Path(git("rev-parse", "--show-toplevel")).resolve() != ROOT:
        raise ValueError("Expected this project's Git root")
    if cmd == "setup":
        cc_graph.setup()
    elif cmd == "hook":
        install_hook()
    elif cmd == "graph":
        if args.op in ("build", "update"):
            print(cc_graph.refresh(rebuild=args.op == "build"))
        else:
            print(cc_graph.query(args.op, args.term))
    elif cmd == "doctor":
        check(ROOT)
        print("Git hooks:", git("config", "--local", "--list").find("core.hookspath=.githooks") >= 0)
        if not cc_graph.PY.exists() or not cc_graph.DB.exists():
            raise ValueError("Run python tools/cc.py setup")
        print(cc_graph.query("search", "spawn_enemy"))
        print("Use python tools/scope.py to check actual Codex discovery.")
    elif cmd == "begin":
        head = git("rev-parse", "HEAD")
        current = read_json(BEGIN)
        if current.get("open") and current.get("head") == head:
            print("Resuming task. Existing baseline retained.")
        else:
            existing = {p: digest(ROOT, p) for p in changed()}
            save(BEGIN, {"head": head, "open": True, "files": existing})
            print(f"{head[:8]}  {len(existing)} pre-existing paths. Inspect git status.")
        refresh()
    elif cmd == "impact":
        assess(ROOT, work(), report=True)
    elif cmd == "sync":
        guides.sync(ROOT)
        refresh()
    elif cmd == "staged":
        staged()
    elif cmd == "finish":
        guides.sync(ROOT)
        check(ROOT)
        assess(ROOT, work(), dict(args.review))
        refresh()
        save(BEGIN, {"open": False})
        print("Reviewed current changes. Stage only owned paths.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
        sys.exit(f"cc: {exc}")
