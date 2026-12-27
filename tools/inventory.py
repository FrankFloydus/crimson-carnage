"""Read-only Godot project index. Works on a checkout or an unpacked snapshot."""

import os
import posixpath
import re
from collections import Counter, defaultdict
from pathlib import Path, PurePosixPath
from urllib.parse import quote


_SKIP = {"authoring", "tools", "cache", "caches", "__pycache__", "node_modules"}
_SHADERS = {".gdshader", ".gdshaderinc", ".shader"}
_ASSETS = {".png", ".jpg", ".jpeg", ".webp", ".svg", ".ogg", ".mp3", ".wav", ".glb", ".gltf"}
_KINDS = {
    ".tscn": "Scenes", ".scn": "Scenes", ".gd": "Scripts",
    ".tres": "Resources", ".res": "Resources",
    **dict.fromkeys(_SHADERS, "Shaders"),
    **dict.fromkeys(_ASSETS, "Assets"),
}
_FIELD = re.compile(r'\b(path|uid|source_file)\s*=\s*"([^"]*)"')
_MAIN = re.compile(r'^\s*run/main_scene\s*=\s*"([^"]*)"')
_DEF = re.compile(r'^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:static|abstract)\s+)?'
                  r'(func|class_name|class|const|var|signal|enum)\s+(\w+)')
_STRING = re.compile(r"""#[^\n]*|('''|\"\"\"|'|")(?:\\.|(?!\1).)*?\1""", re.S)
_LOAD = re.compile(r'\b(preload|load|load_threaded_request)\s*\(\s*$|\b(extends)\s+$')
_INCLUDE = re.compile(r'^\s*#\s*include\s*"([^"]+)"')
_REFERENCE = re.compile(r'"((?:res|uid)://[^"]+)"')


def _skip(name):
    return name.startswith(".") or name.casefold() in _SKIP


def _files(root):
    for folder, dirs, names in os.walk(root):
        here = Path(folder)
        dirs[:] = sorted(d for d in dirs if not _skip(d) and not (here / d).is_symlink())
        for name in sorted(names):
            path = here / name
            if not name.startswith(".") and not path.is_symlink():
                yield path.relative_to(root).as_posix()


def _path(owner, value):
    if value.startswith("res://"):
        return posixpath.normpath(value[6:])
    return posixpath.normpath(posixpath.join(posixpath.dirname(owner), value))


def _gd(text):
    """Extract literals and mask comments and strings before parsing definitions."""
    masked = list(text)
    for match in _STRING.finditer(text):
        token = match[0]
        start, end = match.span()
        if match[1] and len(match[1]) == 1:
            literal = token[1:-1]
            head = _LOAD.search(text[max(0, start - 100):start])
            kind = (head[1] or head[2]) if head else ""
            if kind and kind != "extends" and not re.match(r'\s*[,)]', text[end:end+100]):
                kind = ""  # formatted or concatenated expression
            if not kind and literal.startswith(("res://", "uid://")) and "%" not in literal:
                kind = "literal"
            if kind and ("://" not in literal or literal.startswith(("res://", "uid://"))):
                yield text.count("\n", 0, start)+1, kind, literal
        masked[start:end] = re.sub(r"[^\n]", " ", token)
    yield 0, "source", "".join(masked)


class _Index:
    def __init__(self, root):
        self.files = set(_files(root))
        self.kinds = {}
        self.uids = {}
        self.defs = []
        self.lines = []
        self.refs = []
        self.errors = []
        self.main = None
        pending = []
        for src in sorted(self.files):
            suffix = PurePosixPath(src).suffix.lower()
            if suffix in _KINDS:
                self.kinds[src] = _KINDS[suffix]
            if suffix not in {".tscn", ".tres", ".gd", ".uid", ".import", *_SHADERS} and src != "project.godot":
                continue
            text = (root / src).read_text(encoding="utf-8-sig", errors="replace")
            if suffix in {".uid", ".import"}:
                fields = dict(_FIELD.findall(text)) if suffix == ".import" else {}
                owner = _path(src, fields["source_file"]) if "source_file" in fields else src[:-len(suffix)]
                if owner in self.files:
                    if suffix == ".import":
                        self.kinds.setdefault(owner, "Assets")
                    uid = fields.get("uid", text.strip() if suffix == ".uid" else "")
                    if uid.startswith("uid://"):
                        self.uids[uid] = owner
            elif suffix == ".gd":
                for num, kind, value in _gd(text):
                    if kind != "source":
                        pending.append((src, num, kind, value, ""))
                        continue
                    for line_no, line in enumerate(value.splitlines(), 1):
                        if decl := _DEF.match(line):
                            self.defs.append((decl[2], src, line_no, decl[1]))
                        if line.strip():
                            self.lines.append((src, line_no, line.strip()))
            else:
                if suffix in _SHADERS:
                    text = re.sub(r"/\*.*?\*/", lambda m: "\n"*m[0].count("\n"), text, flags=re.S)
                for num, line in enumerate(text.splitlines(), 1):
                    if src == "project.godot":
                        if match := _MAIN.match(line):
                            pending.append((src, num, "main_scene", match[1], ""))
                        elif not line.lstrip().startswith((";", "#")):
                            for path in _REFERENCE.findall(line):
                                pending.append((src, num, "literal", path, ""))
                    elif suffix in _SHADERS:
                        if match := _INCLUDE.match(line):
                            pending.append((src, num, "include", match[1], ""))
                    elif line.lstrip().startswith(("[gd_scene ", "[gd_resource ", "[ext_resource ")):
                        fields = dict(_FIELD.findall(line))
                        uid = fields.get("uid", "")
                        if line.lstrip().startswith("[ext_resource "):
                            pending.append((src, num, "ext_resource", fields.get("path", ""), uid))
                        elif uid:
                            self.uids[uid] = src

        # Resolve only after all resource headers and sidecars have been read.
        has_main = False
        for src, num, kind, value, uid in pending:
            if value.startswith("uid://"):
                uid, value = value, ""
            target = self.uids.get(uid) or (_path(src, value) if value else "")
            if kind == "main_scene":
                has_main = True
                self.main = target
            if target in self.files:
                self.refs.append((src, num, kind, target))
            elif (kind != "literal" or uid) and not any(_skip(p) for p in target.split("/") if p != ".."):
                missing = " or ".join(filter(None, (uid, value))) or "(empty reference)"
                self.errors.append(f"{src}:{num}  missing {kind} {missing}")
        if not has_main:
            self.errors.append("project.godot  missing run/main_scene")


def issues(root: Path) -> list[str]:
    """Broken static runtime links. Cached imports and computed paths are ignored."""
    return _Index(root).errors


def lookup(root: Path, term: str, limit: int = 5) -> list[str]:
    """Rank definitions, files and direct references without dumping scene data."""
    query = term.strip().removesuffix("()").removeprefix("res://").replace("\\", "/")
    if not query or limit <= 0:
        return []
    idx = _Index(root)
    key = idx.uids.get(query, query).casefold()
    word = re.compile(r"(?<!\w)" + re.escape(key) + r"(?!\w)", re.I)
    matches = {}

    def add(score, path, number=0, detail=""):
        address = (path, number)
        if address not in matches or matches[address][0] > score:
            matches[address] = (score, detail)

    exact = set()
    for path in sorted(idx.kinds.keys() | {"project.godot"} | {d[3] for d in idx.refs}):
        if path not in idx.files:
            continue
        p = PurePosixPath(path.casefold())
        if key in (str(p), p.name, p.stem):
            exact.add(path)
            add(0 if key in (str(p), p.name) else 1, path)
        elif key in p.stem:
            add(7 if p.stem.startswith(key) else 8, path)
        elif key in str(p):
            add(10, path)
    for name, src, num, kind in idx.defs:
        if name.casefold() == key:
            add(0 if kind == "func" else 2, src, num, f"{kind} {name}")
        elif key in name.casefold():
            add(7, src, num, f"{kind} {name}")
    for src, num, kind, target in idx.refs:
        if target in exact:
            add(3, src, num, f"{kind} -> {target}")
        elif src in exact:
            score = 4 if target.endswith((".gd", ".gdshaderinc")) else 5
            add(score, src, num, f"{kind} -> {target}")
    for src, num, line in idx.lines:
        if match := word.search(line):
            call = line[match.end():].lstrip().startswith("(")
            snippet = " ".join(line.split())
            start = max(0, snippet.casefold().find(key) - 36)
            add(3 if call else 6, src, num, snippet[start:start+100])
    ranked = sorted(matches, key=lambda a: (matches[a][0], a[0], a[1]))
    return [f"{src}:{num}  {matches[src,num][1]}" if num else src for src,num in ranked[:limit]]


def render(root: Path) -> str:
    """Generate docs/inventory.md with links relative to docs/."""
    idx = _Index(root)
    groups = defaultdict(list)
    for path in idx.kinds:
        groups[path.partition("/")[0] if "/" in path else "(root)"].append(path)
    uses = Counter(target for _,_,_,target in idx.refs)
    entry = {target for src,_,_,target in idx.refs if src == idx.main}
    def link(path):
        return f"[{PurePosixPath(path).name}](../{quote(path)})"

    main = link(idx.main) if idx.main in idx.files else "unresolved"
    columns = ["Scenes", "Scripts", "Shaders", "Resources", "Assets"]
    lines = ["# Godot inventory", "", f"Main scene · {main}", "",
             f"{len(idx.kinds)} indexed files · {len(idx.refs)} direct links · {len(idx.uids)} resource IDs",
             "", "| Folder | " + " | ".join(columns) + " | Entry points |",
             "| --- | ---: | ---: | ---: | ---: | ---: | --- |"]
    for area in sorted(groups)[:40]:
        paths = groups[area]
        counts = Counter(idx.kinds[p] for p in paths)
        leads = sorted(paths, key=lambda p: (p != idx.main, p not in entry, p.count("/"), -uses[p], p.casefold(), p))
        examples = []
        for category in columns:
            if choices := [p for p in leads if idx.kinds[p] == category]:
                if category == "Scripts" and counts["Scenes"]:
                    choices.sort(key=lambda p: str(PurePosixPath(p).with_suffix(".tscn")) not in idx.kinds)
                examples.append(link(choices[0]))
        lines.append("| " + " | ".join([area, *(str(counts[c]) for c in columns),
                                        " · ".join(examples[:2])]) + " |")
    totals = Counter(idx.kinds.values())
    lines.append("| **Total** | " + " | ".join(str(totals[c]) for c in columns) + " | |")
    if len(groups) > 40:
        lines.extend(["", f"Showing 40 of {len(groups)} folders. Totals include all folders."])
    lines.extend(["", "Shaders include shared .gdshaderinc files. Assets count imported sources once.",
                  "Links cover static text references. Binary resource internals and computed paths are outside this index."])
    return "\n".join(lines)+"\n"
