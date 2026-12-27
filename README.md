# Crimson Carnage · The Tithe

Open project.godot in Godot 4.8 Standard. The project uses GDScript and the Compatibility renderer. Press F5 to play. No browser, web server, external add-on, compiler, or network connection is required. The source project contains the art and sound. Keep .import and .uid files when moving it. The generated .godot directory is disposable.

## Development

See [project guides](docs/index.md) and [local Codex setup](docs/workflow.md) for role discovery, source lookups, asset production and verification. These developer tools are optional for play and level editing.

## Edit the game in 3D

Open **res://levels/TheTithe.tscn**. The first yard, slaughterhouse and churchyard are all in this scene. Select a node in the Scene dock and press F in the 3D view to frame it. W selects the Move tool. Use Ctrl+D to duplicate an instance and Ctrl+S to save. Units are metres. The run heads toward negative Z. Y is height.

1. Expand **Supplies → Farm**. Select **Nails_01**. Its origin is the point of contact with the floor. Set its position to **X −5, Y 1.70, Z 2** to put it on the wooden crate near the middle of the yard. The model's small rotating hover is added above that point. Set Hover and Bob Height to zero to rest directly on the surface. Moving the crate later does not move a separately placed pickup.
2. Drag any scene from **items/** into the level to place a pickup or barrel. The root script exposes the amount and animation. Added items inherit the supplies group. **Shadow.tscn** is a component, not an item. Position items manually on the appropriate storey.
3. Expand **Encounters → Farm → Wave1**. Move a creature or drop a scene from **enemies/**. Set **Zone** (0 farm, 1 slaughterhouse, 2 churchyard) and **Wave** (starting at 1) on its root. Those properties determine activation. The folders are for organization. All waves are visible in the editor. Hide a folder temporarily for a cleaner view and turn it back on before playing.
4. To change scenery, open **world/Level.tscn**. Expand **Farm**, **Abattoir** or **Chapel**. Props such as crates, doors, ramps, decks, hanging carcasses, pillars and windows are independent scenes. Moving a prop moves its colliders. Edit a single placement on the instance, or open its source scene to change every use. Shared structural walls, roofs and floors are grouped by area in **world/architecture/**.
5. Under **Lights** select a **Pendant** or **LightWell** instance. Under **Vertex Light** adjust color, radius, intensity or enabled state, or move the whole instance. Wait briefly for the editor preview. Light changes are reconstructed from the saved nodes. Sun occlusion and some surface shading remain baked. The gameplay RGB555 filter is applied at runtime.
6. On **TheTithe** enable **Skip Title** and select **Start Zone** for a quick test. The spawn marker is the **Player** instance. If you have left it in the first yard, later starting zones use the entrance to the chosen area. Press F6 with TheTithe open. Turn off Skip Title and reset Start Zone to Farm when done.

To try an alternative encounter layout, save TheTithe under a new name and run that scene with F6. For an independent scenery layout also save a copy of world/Level.tscn and use it in the new scene as Architecture. Changes to shared source scenes and shared resources propagate to all instances. Use Make Unique for a local resource variant.

## Tuning and animation

- **Player** exposes ground and air speed, acceleration response, jump, coyote time, input buffering, camera motion, health and starting inventory. It uses a custom feet-based controller. The game integrates up to 10 ms per substep and samples mouse aim every frame.
- **TheTithe → Tuning profiles** exposes Roles and Classic. Expand gameplay/Roles.tres to edit enemy health, damage, shot intervals, spread, fire duration, push and nail combo windows. The difficulty menu scales enemy attacks. Set Target FPS to zero to uncap the game.
- **weapons/Arsenal.tscn** combines the six viewmodel scenes. Open Pistol, Shotgun, Flamethrower, Mace, Nailer or Kick to inspect its mesh hierarchy and AnimationPlayer. The game samples clips against the combat clock and adds shake, bob, input sway and mechanical motion. Adjust trigger times in gameplay/weapons.gd when changing clip timing.
- **enemies/** contains Butcher, Wraith, Boar, Bishop, Hare and Watcher. Each scene includes its skeleton, skin and editable AnimationPlayer clips. The default layered joint solver preserves simultaneous locomotion, attack, hit and burn. Enable **Use Animation Player** on a creature to play the edited clips instead.
- In **enemies/butcher.tscn**, select **Skeleton3D → RightHand → Cleaver** and press **E** to adjust the grip. Edit **enemies/ButcherCleaver.tscn** to change the weapon itself. The blade follows its forearm and retains the edited grip during strikes and dismemberment.
- The Butcher uses **idle**, **walk**, **attack** and **hit** clips in both playback modes. His upper body blends with walking by default. **Use Animation Player** samples full-body poses. Contact is halfway through the 0.66 s attack. Keep hip translation first, then one rotation track per joint in skeleton order.
- Read **AGENTS.md** before creating art. **authoring/butcher/README.md** covers Blender source, frozen UVs, painting, GLB and native scene export. Godot skips the authoring directory.
- To adjust the Hare's grip in `enemies/hare.tscn`, select **Skeleton3D → RightHand → SickleRight** or **Skeleton3D → LeftHand → SickleLeft**. Press **E** to rotate the selected blade around its handle. Each hand follows its own forearm. The two instances share `enemies/HareSickle.tscn` and the existing 256 px skin pages. The original cleaver remains in `enemies/HareCleaver.tscn`.
- Edit **attack_right** and **attack_left** in the Hare's **AnimationPlayer**. The first strike is right-handed. The game alternates hands and samples contact halfway through each clip, at 0.33 seconds by default. In procedural mode the shoulder, elbow, head, ears, apron and torso tracks play over the walking legs. Enable **Use Animation Player** to sample the whole clip. Gameplay damage and cooldown still apply once per swing. The two weapon fields on the root link the blades to the skin shader and death effects.
- **fx/Effects.tscn** manages pooled blood, impact fragments, dust, fire, projectile visuals and decals. **audio/Sound.tscn** owns effects, music and ambience. **ui/HUD.tscn** has an editor preview selector. **render/Atmosphere.tscn** contains the sky. The weapon and world passes use separate cameras and are combined in render/finish.gdshader.
- Edit gameplay inputs in **Project Settings → Input Map**. The Controls page displays the default bindings.

## Default controls

WASD moves. Space jumps. Left mouse attacks. E or right mouse kicks. R reloads the pistol. The shotgun opens, ejects and closes automatically. The wheel or Q cycles weapons. Number keys 1 through 5 select pistol, shotgun, flamethrower, mace and nailgun. Try a falling mace attack, or kick a light enemy toward a solid wall and follow with a nail.

G switches the falling attack between slam and free. N toggles damage numbers. V switches Roles and Classic. Esc or P pauses. F toggles fullscreen. Options offers 240p, 360p, 560p or native rendering. The first movement or attack wakes the encounter.

## Scope of the port

This is the existing three-zone chapter with 35 authored enemy placements in six waves. Two gates open after combat. Check gate triggers and navigation before expanding the level beyond these lanes. The controller reads box colliders and the supplied ramp metadata when play starts. Keep collision boxes axis-aligned and use quarter turns for ramps. Arbitrary rotated boxes use enclosing bounds for movement. Navigation uses a horizontal grid with ramp steering, so routes at overlapping heights will need a multilayer navigation pass for future levels. The baseline floor is Y 0. Swimming, secrets and lever logic are future level features.

The Three.js workshop has been replaced by Godot scene editing and resource properties. Browser saves and workshop JSON are separate. Most weapons and enemies retain the original meshes. The Butcher uses a new Blender body with the original mask and cleaver. Transparency, very small debris, mixing and pathfinding differ from the browser game. Effects use original game samples and bounded particle pools. The level remains playable without the original JavaScript files.

## Reproducible checks

Run from the project directory with the Godot 4.8 console executable on your PATH as godot. Import the project first.

```
godot --headless --editor --import --path .
godot --headless --path . --script res://tests/regression.gd
godot --path . --resolution 1920x1080 --audio-driver Dummy --script res://tests/crowd.gd
godot --path . --resolution 1920x1080 --audio-driver Dummy --script res://tests/crowd.gd -- --native
```

The regression test expects the unmodified map and default balance. It tests controller motion, pickup elevation, five weapons, kick, slam, pinning and state transitions. To isolate progression, the final test applies lethal hits programmatically and moves the player between gates. The stress script runs two four-second samples after warm-up with sustained nail fire, additional radial blood bursts and respawns. It sets generous test health and ammo, disables frame limiting and VSync, and prints JSON summaries. Results are hardware-dependent. See PERFORMANCE.md for the initial measurements.

