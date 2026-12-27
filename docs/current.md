# Current project

## Scope

Crimson Carnage is a standalone Godot 4.8 game. [The Tithe](../levels/TheTithe.tscn) contains the farm, slaughterhouse and churchyard in one continuous chapter. The stock [regression fixture](../tests/regression.gd) expects 35 enemies across six waves (5+5, 6+7, 7+5), 45 supply instances and two gates. The first movement or attack wakes the encounter.

The game runs locally from [project.godot](../project.godot). Godot skips the Blender sources and conversion tools under `authoring/`. Existing runtime assets are sufficient for play. Read [architecture](architecture.md) for ownership and [verification](verification.md) for test commands.

## Tuning

**Keep the current balance unless the user requests changes.** The Butcher and Hare share 58 HP. The larger Butcher has no frontal pellet resistance. Shotgun damage depends on distance, pellet hits and head hits. Preserve the same calculation from every direction.

[Roles.tres](../gameplay/Roles.tres) uses the defaults in [tuning.gd](../gameplay/tuning.gd). [Classic.tres](../gameplay/Classic.tres) overrides selected values. Both profiles inherit the same health defaults. V switches profiles. G controls falling slam and N controls damage numbers independently.

The [generated tuning table](tuning.md) lists all exported parameters and overrides.

The shotgun fires 13 traces, spends one shell and cycles automatically in 1.10 s. The player starts with 18 shells and 96 nails. [Combat checks](verification.md#combat) cover the default loadout.

## Butcher

[Butcher](../enemies/butcher.tscn) is form 0. The skeleton has uniform scale **1.28** from the feet, for a rest height of about 2.50 m. The Blender master and GLB retain their 1.953 m bind height. Keep the rig scale consistent with [convert.gd](../authoring/butcher/convert.gd). Spawning derives hull size, stride, pin offsets and contact shadow from the rig. The navigation cache distinguishes hulls by radius and height.

Keep the mask, `Skeleton3D/RightHand/Cleaver` grip and fixed `iron` joint. Animation track 0 is hip translation followed by rotations in skeleton order. Attack contact is halfway through the 0.66 s clip. [Source notes](../authoring/butcher/README.md) cover the frozen UVs, editable master and native rebuild.

## Hare

[Hare](../enemies/hare.tscn) is form 4 and shares combat kind 0 with the Butcher. Its two [sickle instances](../enemies/HareSickle.tscn) keep separate local grips. `attack_right` opens the sequence, then `attack_left`. Both contact at 0.33 s. Dismemberment throws one weapon fragment per hand. A successful wall pin keeps the body intact.

## Limits

The navigation grid is horizontal with ramp steering. Overlapping walkable floors need additional routing. Regression checks use the stock layout and simulated kills for progression. The [crowd baseline](../PERFORMANCE.md) covers the first yard. Check [WAV shutdown](verification.md#wav-shutdown) when a successful test reports audio resources at exit.
