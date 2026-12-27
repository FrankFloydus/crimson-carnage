---
name: cc-workbench
description: Route tasks in the Crimson Carnage Godot checkout, identify affected contracts, assign one writer per file and hand results back to the lead.
---

# Crimson Carnage workbench

## Locate the game

Use `git rev-parse --show-toplevel` and confirm the assigned checkout. Require `config/name="Crimson Carnage"` in its `project.godot`. Stop on a mismatch. Read `AGENTS.md` and `docs/current.md`. Follow `docs/index.md` to the relevant section. Use English for project files.

From the root the lead runs `python tools/cc.py begin`. Check the existing diff and preserve user work. Use `python tools/cc.py lookup TERM` with a node, script or mechanic and `python tools/cc.py read verification#combat` for focused checks. Inspect the actual scene or code before deciding scope. Use `python tools/cc.py doctor` to diagnose setup issues.

## Assign by outcome

The lead chooses specialists and assigns explicit paths. Specialists do not subdelegate. One writer owns a file for the duration of a handoff, including generated scenes, tests and guides.

| Outcome | Specialist | Start here |
| --- | --- | --- |
| Visual direction, source production, texture and art review | cc_art_director | `docs/art-direction.md`, `docs/asset-pipeline.md`, `authoring/<asset>/` |
| Rig, clip, attachment or first-person motion | cc_animation | Authored master, actor or weapon tracks |
| Player, combat, weapons, pickup rules, balance | cc_gameplay | `gameplay/game.gd`, `player/`, `gameplay/weapons.gd`, `items/pickup.gd` |
| Enemy behavior, wave logic, actor state | cc_enemies | `gameplay/encounters.gd`, `enemies/creature.gd` |
| Layout, placements, collision, scenery or lamps | cc_level | `levels/TheTithe.tscn`, `world/Level.tscn` |
| Shader, compositor, effects, HUD | cc_render | `render/`, `fx/`, `ui/` |
| Measured frame-time or memory issue | cc_perf | `PERFORMANCE.md`, `tests/crowd.gd` |
| Reproduction, test coverage, acceptance evidence | cc_verify | `docs/verification.md`, `tests/` |
| Independent read-only assessment | cc_review | Assigned diff, contracts and evidence |

For shared work name one integrator. A new enemy can pass from art to animation to actor integration, then to placement. Transfer the scene explicitly between writers. Use `docs/architecture.md` for boundaries. A lead handling a small task directly follows the same checks.

## Close the task

Inspect `python tools/cc.py impact` and the final diff. Have the responsible owner record any new recurring failure, trigger, remedy and check in the nearest assigned guide. Review-only roles send findings to the lead. The lead runs `python tools/cc.py sync` and `python tools/cc.py finish`. Report changed paths, tests, untested cases and decisions that affect later work.
