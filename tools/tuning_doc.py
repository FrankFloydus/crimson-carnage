"""Generate docs/tuning.md from the two Godot profiles without running scripts."""

import math
import re
from pathlib import Path


_GROUP = re.compile(r"""@export_group\s*\(\s*(["'])(.*?)\1(?:\s*,\s*["'][^"']*["'])?\s*\)""")
_FIELD = re.compile(r"var\s+(\w+)\s*(?::\s*(int|float|bool)?)?\s*=\s*(.+)")
_DIGITS = r"[0-9](?:_?[0-9])*"
_NUMBER = re.compile(rf"[+-]?(?:{_DIGITS}(?:\.(?:{_DIGITS})?)?|\.{_DIGITS})(?:[eE][+-]?{_DIGITS})?")


def _lines(root, name):
    source = f"gameplay/{name}"
    comment = "#" if name.endswith(".gd") else ";"
    text = (root / source).read_text(encoding="utf-8-sig")
    for number, line in enumerate(text.splitlines(), 1):
        line = line.partition(comment)[0].strip()
        if line:
            yield f"{source}:{number}", line


def _literal(where, name, value, expected=None):
    if value in ("true", "false"):
        kind = "bool"
    elif _NUMBER.fullmatch(value) and math.isfinite(float(value)):
        kind = "float" if re.search("[.eE]", value) else "int"
    else:
        raise ValueError(f"{where}: {name} needs a numeric or boolean literal, got {value[:80]!r}")
    if expected and kind != expected and (expected, kind) != ("float", "int"):
        raise ValueError(f"{where}: expected {expected} for {name}, got {value!r}")
    return expected or kind


def _defaults(root):
    fields = {}
    group = "General"
    pending = None
    for where, line in _lines(root, "tuning.gd"):
        if pending:
            pending = None
        elif match := _GROUP.fullmatch(line):
            group = match[2] or "General"
            continue
        elif not line.startswith("@export"):
            continue
        elif line == "@export":
            pending = where
            continue
        else:
            line = re.sub(r"^@export\s+", "", line)
        match = _FIELD.fullmatch(line)
        if not match:
            raise ValueError(f"{where}: unsupported export {line[:80]!r}. Use @export var name := literal.")
        name, declared, value = match.groups()
        if name in fields:
            raise ValueError(f"{where}: duplicate export {name}")
        fields[name] = (group, value, _literal(where, name, value, declared))
    if pending:
        raise ValueError(f"{pending}: @export needs a variable declaration")
    if not fields:
        raise ValueError("gameplay/tuning.gd: no exported tuning fields found")
    return fields


def _overrides(root, profile, fields):
    values = {}
    in_resource = False
    seen = False
    for where, line in _lines(root, profile):
        if line.startswith("["):
            in_resource = line == "[resource]"
            seen |= in_resource
        elif in_resource:
            key, separator, value = line.partition("=")
            name = key.strip()
            if not separator:
                raise ValueError(f"{where}: expected a property assignment, got {line[:80]!r}")
            if name in {"script", "resource_name", "resource_local_to_scene"} or name.startswith("metadata/"):
                continue
            if name not in fields:
                raise ValueError(f"{where}: unknown field {name!r}. Check exports in gameplay/tuning.gd.")
            if name in values:
                raise ValueError(f"{where}: duplicate override for {name}")
            _literal(where, name, value.strip(), fields[name][2])
            values[name] = value.strip()
    if not seen:
        raise ValueError(f"gameplay/{profile}: missing [resource] section")
    return values


def render(root: Path) -> str:
    """Return a stable table in Inspector declaration order."""
    fields = _defaults(root)
    profiles = [_overrides(root, name, fields) for name in ("Roles.tres", "Classic.tres")]
    rows = [
        "# Combat tuning",
        "",
        "Defaults come from [tuning.gd](../gameplay/tuning.gd). "
        "**Bold** values are explicit overrides in [Roles.tres](../gameplay/Roles.tres) "
        "or [Classic.tres](../gameplay/Classic.tres). Other values inherit the default.",
        "",
        "| Group | Export | Default | Roles | Classic |",
        "| --- | --- | ---: | ---: | ---: |",
    ]
    previous = None
    for name, (group, default, _) in fields.items():
        label = group.replace("|", r"\|") if group != previous else ""
        cells = [f"**{p[name]}**" if name in p else default for p in profiles]
        rows.append(f"| {label} | `{name}` | {default} | {cells[0]} | {cells[1]} |")
        previous = group
    return "\n".join(rows) + "\n"
