"""On-demand Code Review Graph adapter. Data, registry and interpreter stay in this clone."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / ".codex/.local"
ENV = LOCAL / "graph"
PY = ENV / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
DB = LOCAL / "index/graph.db"
PACKAGE = "code-review-graph==2.4.0"


def setup():
    uv = shutil.which("uv")
    if not PY.exists():
        if uv:
            subprocess.run([uv, "venv", "--python", "3.13", str(ENV)], check=True)
        else:
            subprocess.run([sys.executable, "-m", "venv", str(ENV)], check=True)
    installer = [uv, "pip", "install", "--python", str(PY)] if uv else [str(PY), "-m", "pip", "install"]
    subprocess.run([*installer, PACKAGE], check=True)
    print(refresh(rebuild=True))


def invoke(*args, write=False):
    if not PY.exists():
        raise ValueError("Run python tools/cc.py setup in this checkout.")
    env = dict(os.environ, CRG_HOME=str(LOCAL / "home"), CRG_DATA_DIR=str(DB.parent),
               CRG_READ_ONLY="0" if write else "1", PYTHONUTF8="1", DO_NOT_TRACK="1")
    run = subprocess.run([str(PY), "-I", "-m", "code_review_graph", *args, "--repo", str(ROOT)],
                         cwd=ROOT, env=env, capture_output=True, encoding="utf-8",
                         errors="replace", timeout=90 if write else 20)
    if run.returncode:
        raise ValueError((run.stderr or run.stdout or "Graph command failed")[-480:])
    return run.stdout.strip()


def refresh(rebuild=False):
    cmd = "build" if rebuild or not DB.exists() else "update"
    return invoke(cmd, "--no-follow-symlinks", write=True).splitlines()[-1]


def query(op, term):
    if not DB.exists():
        raise ValueError("Index not built. Run python tools/cc.py setup or use cc.py lookup.")
    if not term or len(term) > 160 or term.startswith("-") or any(c in term for c in "\n\r\x00"):
        raise ValueError("Supply one short symbol or project-relative path.")
    if op == "impact":
        f = (ROOT / term).resolve()
        if not f.is_file() or ROOT not in f.parents or any(s.startswith(".") for s in f.relative_to(ROOT).parts):
            raise ValueError("Use an existing project source path.")
        args = ["impact", "--files", f.relative_to(ROOT).as_posix(), "--detail-level", "minimal", "--max-results", "5"]
    elif op == "search":
        args = ["search", term, "--limit", "5"]
    elif op == "callers":
        args = ["query", "callers_of", term]
    else:
        raise ValueError("Use search, callers or impact.")
    data = json.loads(invoke(*args))
    if data.get("status") != "ok":
        return str(data.get("message") or data.get("error") or "No indexed match")[:350]
    if op == "impact":
        return (data["summary"][:400] + "\nUnresolved calls: " +
                str(data.get("unresolved_call_sites", "?")) + ". Check scene and runtime links separately.")
    hits = data.get("results", [])
    out = []
    for row in hits[:5]:
        path = Path(row["file_path"])
        if path.is_absolute():
            if ROOT not in path.parents:
                continue
            path = path.relative_to(ROOT)
        line = (row.get("call_site") or {}).get("line") or row.get("line_start", "?")
        out.append(f"{path.as_posix()}:{line}  {row.get('kind', '')} {row.get('name', '')}"[:210])
    if len(hits) > 5 or data.get("results_omitted"):
        out.append("First 5 matches. Narrow the query.")
    return "\n".join(out) or "No indexed matches. Check cc.py lookup and the source."


def serve():
    if not PY.exists():
        raise SystemExit("Local graph missing. Run python tools/cc.py setup.")
    if Path(sys.prefix).resolve() != ENV.resolve():
        raise SystemExit(subprocess.call([str(PY), "-I", str(Path(__file__).resolve()), "serve"], cwd=ROOT))
    os.environ.update(FASTMCP_CHECK_FOR_UPDATES="off", DO_NOT_TRACK="1")
    from fastmcp import FastMCP
    server = FastMCP("Crimson Carnage")

    @server.tool
    def cc_search(symbol: str) -> str:
        """Find up to five code symbols in this checkout."""
        return query("search", symbol)

    @server.tool
    def cc_callers(symbol: str) -> str:
        """Locate up to five indexed callers. Check dynamic calls separately."""
        return query("callers", symbol)

    @server.tool
    def cc_impact(path: str) -> str:
        """Summarize code dependencies of one repo-relative source file."""
        return query("impact", path)

    server.run(transport="stdio", show_banner=False)


if __name__ == "__main__":
    if sys.argv[1:] != ["serve"] or 'config/name="Crimson Carnage"' not in (ROOT / "project.godot").read_text():
        raise SystemExit("Expected the Crimson Carnage project and serve command.")
    serve()
