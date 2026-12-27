# Crimson Carnage architecture

## Entry points

[project.godot](../project.godot) starts [The Tithe](../levels/TheTithe.tscn) in Godot 4.8 Standard, GDScript, GL Compatibility. F5 runs the project. F6 runs the open scene. The level root inherits four scripts in order.

| Start here | Responsibility |
| --- | --- |
| [game.gd](../gameplay/game.gd) | Menu, preferences, input, start, replay, frame integration |
| [weapons.gd](../gameplay/weapons.gd) | Weapon selection, input buffering, firing, kick, strike, slam, cycle cues |
| [encounters.gd](../gameplay/encounters.gd) | Placement index, spawning, AI, attack timing, poses, waves and gates |
| [combat.gd](../gameplay/combat.gd) | Shared state, traces, hit resolution, death, pins, projectiles and explosions |

These are methods on one level instance. `p` holds the player state, `s` the run and action clocks, `cfg` the settings and `mob` the active enemies. `apply_settings()` selects a [tuning profile](current.md#tuning).

## Controller and simulation

`game.simulate()` applies mouse look and consumes hit stop before advancing in steps of at most 10 ms. Each step runs player movement, weapons, rounds, enemies and progression in that order. Enemy poses, camera and viewmodels update after the steps. Sample animation from the corresponding simulation clock so pauses and impact freezes stay synchronized.

[controller.gd](../player/controller.gd) owns the feet, jump buffer, coyote time, velocity, camera bob, strafe roll and recoil. [motion.gd](../gameplay/motion.gd) handles hull movement, height queries, rays and ramp steering. Navigation grids use radius and height as the cache key. Gate state changes invalidate them.

## Weapons and animation

Follow `advance_weapons()` into `fire()` or `strike()`, then `trace()`, `update_rounds()` and `hit()` as appropriate. [Arsenal.gd](../weapons/Arsenal.gd) samples the first-person clips and adds sway, mechanical movement and muzzle effects. Match contact poses, sound cues and damage clocks. See [combat checks](verification.md#combat).

## Enemies

`spawn_enemy()` reads the scene's form and derives combat kind as `form % 4`. Forms 0 through 5 are Butcher, Wraith, Boar, Bishop, Hare and Watcher. The model faces local +Z from a floor pivot. AI sets position and yaw. [creature.gd](../enemies/creature.gd) poses the skeleton and updates exposure, hit, burn and wounds on a local shader material.

Butcher and Hare layer upper-body attacks over locomotion. **Use Animation Player** selects full-body playback. The attack clock covers the first half, then `swing_end` drives recovery. Rotate a held mesh under its hand socket to change the grip. [Effects.gd](../fx/Effects.gd) uses the current joint pose and that local transform when scattering weapons.

## World placement

Edit wave and supply instances in [The Tithe](../levels/TheTithe.tscn). Set enemy **Zone** and **Wave** on the root. Folder names only organize the tree. Place a pickup's origin on the intended supporting surface. [pickup.gd](../items/pickup.gd) adds hover and rotation to its model.

Edit structures, mounted lights and props in [Level.tscn](../world/Level.tscn). Collider bins rebuild at start. Keep boxes axis-aligned and turn ramps by quarter turns. [Relight.gd](../world/Relight.gd) updates vertex lighting. See the [placement walkthrough](../README.md#edit-the-game-in-3d).

## Render and HUD

[display.gd](../render/display.gd) creates WorldPass, WeaponPass and HudPass. [finish.gdshader](../render/finish.gdshader) combines world and arms with RGB555 quantization and 2×2 dithering. The HUD stays 360 pixels high. [HUD.gd](../ui/HUD.gd) handles menus and combat overlays. [HitNumbers.gd](../ui/HitNumbers.gd) groups hits by target and attack type.

## FX and audio

[Effects.gd](../fx/Effects.gd) owns particle pools, stamps, projectile visuals and moving fragments. Combat owns projectile hits. [Sound.gd](../audio/Sound.gd) routes [sample keys](../audio/Bank.gd), pooled voices, score and ambience through private mixer buses. Use `ambience()` for a resumable pause and `stop_all()` to end a session.
