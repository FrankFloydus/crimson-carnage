# Crimson Carnage

These instructions apply inside the Crimson Carnage Git root. Check `git rev-parse --show-toplevel` and `config/name="Crimson Carnage"` in project.godot. Use English in project files. Protect existing edits, scene overrides, and unsaved Blender and Godot sessions.

## Start

The lead runs `python tools/cc.py begin` once before edits. Read the relevant section of [current](docs/current.md) and [routes](docs/index.md). For discovery use `python tools/cc.py lookup TERM`, `python tools/cc.py read verification#combat` or the three project graph tools. Check the real scene and source for dynamic calls. Keep output narrow. Avoid entire packed scenes, generated JSON and logs.

## Assign

Use the relevant project skill and delegate independent work when useful. Start with one or two specialists. Give each a goal, allowed paths, constraints, evidence and a stop condition. One writer per file, resource or live scene. The lead integrates. No nested teams. In a client without these profiles, follow their local instructions directly and report the limitation.

- Any new or revised art → `cc_art_director` and `cc-art-direction`. Use the [asset pipeline](docs/asset-pipeline.md) from Blender silhouette through measured UVs, frozen layout, guided 256 px diffuse bake and in-game review. Preserve editable pivots. Rig, clips, attachments and first-person motion → `cc_animation`.
- Player, combat, weapons, pickups and tuning → `cc_gameplay`. AI and attacks → `cc_enemies`. Maps, collision, placement and navigation → `cc_level`.
- Retro rendering, effects and HUD → `cc_render`. Measurement → `cc_perf`. Tests → `cc_verify` and `cc-verify`. Independent read-only review → `cc_review`. Cross-domain routing → `cc-workbench`.

## Finish without asking the user to maintain docs

Each owner updates the nearest affected guide in the same change. Record a recurring mistake as trigger, remedy and verification in the owning skill. Reviewers send evidence to the lead. Keep confirmed facts in guides, trials in experiments and durable choices in decisions. Preserve the user's balance direction in [current](docs/current.md).

The lead runs relevant tests, `python tools/cc.py impact`, `python tools/cc.py sync` and `python tools/cc.py finish`. Resolve flagged guides or document why an unchanged guide remains accurate using [the review procedure](docs/workflow.md). Never fabricate evidence or mark a visual approved for the user. Report tests, limits and changed paths. Commit or push only within the user's authorization.
