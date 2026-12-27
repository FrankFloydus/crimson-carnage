---
name: cc-verify
description: Run targeted Crimson Carnage regression, asset, level, graphics and performance checks and report reproducible evidence with coverage limits.
---

# Crimson Carnage verification

Confirm the Git root and `config/name="Crimson Carnage"` in `project.godot`. Read `AGENTS.md`, `docs/verification.md` and the affected contracts in `docs/architecture.md`. Use the assigned checkout and an isolated staging copy for imports, fixture writes or converters. Preserve user overrides and preferences. Run commands from the staging root. Substitute the local Godot 4.8 Standard executable for `godot`.

## Start with the affected behavior

Reproduce the problem with a fixed scene, input sequence and expected outcome. Verify the fix, an adjacent case and a restart. Record the command, build, renderer, exit code, assertions and visible evidence. Read logs for parser and runtime errors even when the process exits successfully.

```sh
godot --headless --editor --import --path .
godot --headless --path . --script res://tests/regression.gd --quit-after 600
```

Check the final `INTEGRATION` summary. Stock regression expects at least 121 colliders, 2 gates, 45 pickups and 35 enemy placements. It forces kills and moves the player between gates. Verify real navigation and timing separately. For intentional layout or balance changes, identify changed assumptions and use a focused scenario alongside the baseline.

## Choose focused checks

- **Combat and movement**. Follow `python tools/cc.py read verification#combat`. Check weapon cadence, ammo, kick-to-nail, slam, pickup elevation and reset as relevant.
- **Level and lights**. Traverse a ramp, cross an opened gate and restart. In a disposable copy, change a Pendant or LightWell in `world/Level.tscn`, wait for preview, save and reopen. Check that mesh paths and baked sources survive.
- **Art and animation**. Use `authoring/butcher/README.md` for the source checks. For the Butcher, pass the absolute path to `authoring/butcher/verify.gd` to Godot with `--headless --path . --fixed-fps 120 --script <absolute-file> --quit-after 1400`. Verify its final sample and failure counts. Converters rewrite scenes.
- **Rendering**. Capture the yard and interior on an actual Compatibility renderer at 640 × 360. Check 240p, 560p, native, resize, HUD and weapon edges where relevant. Headless logic checks cannot establish visible quality.

## Compare performance only when relevant

```sh
godot --path . --resolution 1920x1080 --audio-driver Dummy --script res://tests/crowd.gd
godot --path . --resolution 1920x1080 --audio-driver Dummy --script res://tests/crowd.gd -- --native
```

Match build, GPU, driver, window state and output dimensions. Compare the 5- and 32-enemy samples, workload counts, median, p95, p99 and draw calls. Use `PERFORMANCE.md` as historical context. These short frame intervals include simulation and rendering. Report skipped checks and remaining risk. Send defects and reusable failure lessons to the lead with paths, reproduction and impact.
