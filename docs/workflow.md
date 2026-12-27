# Project tools

## First use

Open the Git folder containing [project.godot](../project.godot) in Codex. Review the checkout, trust this folder in the app if appropriate, then use a **new project chat**. The project configuration, nine agent files in `.codex/agents/` and three skills in `.agents/skills/` belong to this checkout. A projectless conversation can retain its original catalog. Never register the profiles in the home folder, a parent folder or a shared marketplace. Profiles inherit the parent session. The reviewer follows read-only instructions. This is a working agreement, not a separate security boundary.

The game runs independently of the developer tools. For the workbench use Git, Python 3.11+ and preferably uv. Python 3.10 also works with tomli or toml available. Only `setup` installs dependencies. Only `hook` enables a Git hook, using this clone's local Git configuration. Neither command changes Codex's user configuration. Run from the checkout root.

```powershell
python tools/cc.py setup
python tools/cc.py hook
python tools/cc.py doctor
python tools/scope.py
```

The Windows scope check uses the desktop `codex.exe`, reads tool schemas and skill locations in memory and checks MCP registration. It requires the exact local catalogs at the root and inside `authoring/` and `gameplay/`, and requires their absence in the parent. Add `--outside "path/to/another/project"` for extra controls. `--isolated` uses a temporary test home to simulate discovery in a trusted clone. It does not activate the real app. Reopen the project after profile or configuration edits.

## Small context

1. Lead runs `python tools/cc.py begin` once. This preserves a digest of pre-existing work, refreshes the local graph when installed and resumes an unfinished task on the same HEAD. Check `git status --short` for ownership. Keep one lead per worktree.
2. Use `python tools/cc.py lookup spawn_enemy` for exact definitions and references, including Godot text scenes, resource paths and UIDs. Use `python tools/cc.py read verification#combat` to print one guide section. Without the heading, `read` lists section names.
3. For callers use `python tools/cc.py graph callers spawn_enemy`. Other examples are `graph search equip` and `graph impact gameplay/combat.gd`. Code Review Graph 2.4.0 lives in `.codex/.local/graph`. Run `graph build` after moving a checkout and `graph update` after edits. Use plain `lookup` without the graph. The optional stdio MCP equivalent exposes only cc_search, cc_callers and cc_impact. All use the current clone with bounded output. No HTTP listener, watcher or remote embeddings.
4. Confirm the result at the actual call or scene. Static analysis misses some GDScript symbols, signals, binary resources and computed paths. An empty impact list cannot establish that a change is safe. Use targeted excerpts, a bounded diff and the original error lines. Never paste the complete Codex prompt or packed arrays into reports.

## Review procedure

The lead runs `python tools/cc.py impact`. The [route table](../tools/routes.json) maps changed paths to owners and relevant guides. An owner should correct the relevant paragraph as part of the task. Use verified behavior and concrete tests. Preserve unrelated work. If two owners need the same page, give their findings to the lead for a single edit.

- New runtime fact or workflow change → update its owning guide. Keep [current](current.md) short.
- New verified artistic convention → update [art direction](art-direction.md) or [asset production](asset-pipeline.md). Keep per-asset evidence with its source.
- A repeated mistake → add the trigger, remedy and check to the relevant local skill. Remove obsolete instructions. A failed trial belongs in `docs/experiments/` when worth retaining. Create a short note in `docs/decisions/` for a durable cross-system decision. Never promote an unapproved proposal or an unverified result.
- If the contract remains unchanged, the lead records the concrete reason, for example `python tools/cc.py finish --review level "Relocated a crate on the same deck. Placement and collision rules still apply."`. Repeat the option for other flagged areas. Local review notes cover the exact affected files and guide contents. Changing those invalidates the note.

Run `python tools/cc.py sync` to regenerate the navigation, Godot inventory and tuning tables from real sources. It never writes narrative guides. `python tools/cc.py finish` also syncs, checks links, profiles, resource references and guide coverage, then refreshes the graph. Fix failures within the task. Report any gaps. Never assign maintenance to the user.

## Commit checks

Only commit or push when requested. Stage explicit paths. The optional pre-commit runs `python tools/cc.py staged` on a temporary copy of the complete Git index. Unstaged guides cannot satisfy the check. A precise no-change reason remains local. CI runs `python tools/cc.py check` and the workflow tests without private state or an installed graph. Human-readable conclusions, generated art quality and passing gameplay still require real verification.

To disable this checkout's hook, check `git config --local --get core.hooksPath` and unset that local value only if it is `.githooks`. Avoid replacing an existing hook. The project does not install Codex lifecycle hooks or global plugins. Generated graph data, receipts and the environment are disposable within `.codex/.local/`.
