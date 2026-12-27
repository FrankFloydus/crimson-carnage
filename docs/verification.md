# Verification

## Setup

Run from the repository root in PowerShell with Godot 4.8 Standard. Set `GODOT` to the console executable or put `godot` on PATH. Use the same shell for the commands below.

```powershell
$godot = if ($env:GODOT) { $env:GODOT } else { 'godot' }
& $godot --version
& $godot --headless --editor --import --path .
```

Check the exit code and log for missing resources, parser errors and failed imports. Reimport after changing asset sources. Run the relevant checks below, then review the diff before finishing.

## Combat

Run the [integration test](../tests/regression.gd) from the project root after [import](#setup).

```powershell
$godot = if ($env:GODOT) { $env:GODOT } else { 'godot' }
& $godot --headless --path . --script res://tests/regression.gd --quit-after 600
$LASTEXITCODE
```

The stock project prints `INTEGRATION 47 checks, failures []` and exits with code 0. A timeout without that summary is inconclusive. The test drives the real scene at 120 simulation steps per second with Roles and slam enabled. It covers acceleration, jumping, ramp and pickup height, five weapons, kick, hit stop, wall pinning, barrel detonation, gates, death and replay. It kills waves programmatically and moves the player between gates. Check normal combat and traversal in play too.

- Compare Roles and Classic with V. Check pistol body and head hits. For shotgun changes, hold target, distance, pellet spread and head hits constant in an isolated test. Changing only target yaw must leave damage unchanged.
- Hold fire through the shotgun cycle. Try an early tap, a tap during the last 180 ms, R, a kick and a weapon swap. Check one ammo spent per shot and no early second shot.
- Compare falling mace attacks with G enabled and disabled. Watch contact, recovery and hit stop. Use N to check that damage labels clear independently.
- Kick a light target against a wall, then fire a nail. Check impact, enemy death, pinning and clean restart.

## Enemies

Run the [Butcher verifier](../authoring/butcher/verify.gd) as an external script because Godot skips the authoring directory.

```powershell
$probe = (Resolve-Path './authoring/butcher/verify.gd').Path
& $godot --headless --path . --fixed-fps 120 --script $probe --quit-after 1400
```

Require the final zero-failure summary. Inspect both playback modes, changed grip, equipped level instances and death fragments. Check Hare strikes separately. Verify alternating hands, contact at 0.33 s, forward recovery after a miss and no follow-through after an interrupted wind-up.

## Level and presentation

F5 starts the chapter. For a targeted F6 run, use **Skip Title** and **Start Zone** on TheTithe. Restore the authored defaults before saving. Verify the moved collider, pickup height, ramp entry, spawn wave, light response and both gates as applicable. Intentional layout changes may invalidate the stock counts in the regression fixture.

At 640×360 and native resolution inspect the weapon pass, grip, HUD alignment, hit effects and readability in light and shadow. Check 240p and 560p for rendering changes. Test audio with a real output driver, including pause, restart and exit.

## Performance

Use an active graphics window for [crowd.gd](../tests/crowd.gd).

```powershell
& $godot --path . --resolution 1920x1080 --audio-driver Dummy --script res://tests/crowd.gd
& $godot --path . --resolution 1920x1080 --audio-driver Dummy --script res://tests/crowd.gd -- --native
```

Capture `CROWD HARDWARE` and both `CROWD RESULT` lines. Each run samples 5 and 32 enemies for four seconds each after 650 ms warm-up. Check rendered frames, population, shots and FX counts before comparing median, p95 and draw calls. Match build type, GPU, resolution, VSync and window state. [Initial measurements](../PERFORMANCE.md) used a minimized debug window with rendering active. They describe one machine.

## WAV shutdown

Some headless runs print ObjectDB and resource-in-use diagnostics **after** the integration summary. Capture the full log outside the repository.

```powershell
$log = Join-Path ([System.IO.Path]::GetTempPath()) 'cc-regression-verbose.log'
& $godot --headless --verbose --path . --script res://tests/regression.gd --quit-after 600 *> $log
$LASTEXITCODE
Select-String -Path $log -Pattern 'INTEGRATION|SCRIPT ERROR|ERROR:|Leaked instance:|Resource still in use:'
```

Compare with an unchanged checkout using the same engine and flags. The known signature includes `AudioStreamWAV` and `AudioStreamPlaybackWAV` at teardown. Counts can vary. Report the test result and shutdown diagnostics separately. Investigate earlier errors, new leaked types, missing summaries or nonzero exits. For audio changes inspect [stop_all and bus removal](../audio/Sound.gd), the test's final wait and repeated restarts. A headless run cannot establish audible quality.
