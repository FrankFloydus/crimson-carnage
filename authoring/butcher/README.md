# Butcher A | Source and rebuild notes

The left figure in `review/concept.png` is the target. An oversized shoulder line and a low mask distinguish this enemy from the Hare. The back has crossed straps. The front is continuous black rubber, with a blood-darkened hem. One long yellow glove contrasts with the exposed striking arm. The original mask and cleaver retain their geometry, UV corners and painted textures. The mask is translated to clear the chest. The weapon's origin is inside the fist.

## Edit the current asset

The Godot scene scales **Skeleton3D** uniformly by 1.28 from the feet. This puts the mask crown at 2.50 m in the rest pose, above the Hare's 2.19 m ear tips. The Blender master and GLB retain the original 1.953 m bind height. The scene converter sets the game scale. If changing it, keep the three axes equal and mirror the value in `convert.gd` for future builds. Spawning derives the hull, contact shadow, stride and pin dimensions from the rig scale. Both enemies still share the same combat profile.

- In Godot, open `res://enemies/butcher.tscn`. Select **Skeleton3D → RightHand → Cleaver**, then use **E** to adjust its local angle. The parent socket follows the forearm. The blade is an instance of `res://enemies/ButcherCleaver.tscn`. The held weapon field also connects the shader and the detached weapon on death.
- In Blender 4.2 open `Butcher.blend`. The four image pages are packed. The viewport starts in flat textured mode with overlays hidden. Use the viewport overlay button to see the rig. The armature is named **Butcher**. In the NLA Editor unmute only the desired track. The default preview is **idle**. All clips start at frame 1. The source runs at 100 fps for precise timing, independent of the runtime frame rate.
- `Butcher.glb` is an interchange file with the same meshes, skin, rigid blade and four clips. Native Godot scenes are generated in parallel from the same Blender data via `asset.json`. This preserves the creature shader, per-corner shading, wound UVs, native editable tracks and an independent weapon instance. The GLB itself uses simple diffuse materials. The final look is in Godot.

| Action | Blender frames | Length | Purpose |
| --- | --- | --- | --- |
| idle | 1–321 | 3.20 s | Breath and head sway |
| walk | 1–81 | 0.80 s | In-place stride |
| attack | 1–67 | 0.66 s | Contact at frame 34, 0.33 s after onset |
| hit | 1–45 | 0.44 s | Short recoil and settle |

The game samples the same clips in both playback modes. By default locomotion continues under upper-body actions. **Use Animation Player** samples the complete pose. Preserve track 0 as hip translation, then one rotation per joint in skeleton order. The iron joint stays fixed. Keep all non-hip motion rotational. Held items use their child transform. Attack damage and cooldown remain in gameplay code.

## Rebuild in a staging copy

Run the following PowerShell commands from a disposable copy of the game root. The native converter writes both scenes, replacing local edits in that copy. Carry any custom Godot grip and clip adjustments forward before publishing. The protected authoring folder is excluded from Godot import by `.gdignore`.

```powershell
$author = (Resolve-Path './authoring/butcher').Path
$blender = 'C:/Program Files/Blender Foundation/Blender 4.2/blender.exe'
$godot = if ($env:GODOT) { $env:GODOT } else { 'godot' }
& $blender -b --factory-startup --python-exit-code 1 -P "$author/export_master.py"
& $godot --headless --path . --import
& $godot --headless --path . --script "$author/convert.gd"
& $godot --headless --path . --fixed-fps 120 --script "$author/verify.gd" --quit-after 1400
& $godot --headless --path . --script res://tests/regression.gd --quit-after 600
```

**For manual Blender edits** save `Butcher.blend` before running the above. `export_master.py` reads that saved master, updates the GLB and intermediate data, and leaves the master intact. Keep the four object names, armature, axis-aligned rest bones, game joint hierarchy, named one-strip NLA tracks and `Paint` UV layer. Apply mesh edits in Edit Mode. Keep the character meshes at identity and the Cleaver bone-parented to iron. The native scene references the PNGs in `enemies/skins/`. Save any repainted pages externally and sync the PNGs explicitly. A PNG packed into Blender alone will not change the game.

**For a fresh bake and generated rig** run the following in a staging copy before the commands above. This regenerates the master from `PackedSource.blend`, the paint layers and `animate.py`, replacing manual master changes in the copy.

```powershell
& $blender -b --factory-startup --python-exit-code 1 -P "$author/finish.py"
Copy-Item "$author/skinSlaughter0.png","$author/skinSlaughter1.png" -Destination './enemies/skins/'
& $blender -b --factory-startup --python-exit-code 1 -P "$author/check_source.py"
```

## From shape to diffuse

1. `legacy.json` contains the original artist-approved geometry used for the mask and cleaver. `forms.py` builds the new clay, seam topology, rig anchors and material regions. Use the argument `-- clay` for preview only. Rebuilding with `-- pack` calls `pack.py` and creates a **new layout** requiring new painting. Always start that operation in a separate directory. UVPackmaster 3 is needed only for new packing.
2. `PackedSource.blend` is the authoritative pre-paint model. `tailor.py` records the elbow, cuff and neck fitting adjustment, already applied. The fit preserved every UV corner. `audit.json` records the new pages' area-weighted p10, median and p90 density, degenerates, overlap and occupancy. The inherited pages retain their original UVs.
3. `wire.ps1` draws the chart and material guides from the exported corner lists. `guide.py` projects `material.png`, a material study based on the concept, onto the actual UVs. The **Ground** images align color and anatomy. The **Paint** images are ImageGen underpaintings guided by the packed charts, clay, concept and Medical atlas reference. They are retained for further painting.
4. `finish.py` combines these layers in Blender with temporary per-corner region masks. Cycles bakes emission at 256 × 256 with four pixels of extension. The packed master uses nearest sampling. The original `skinHunt0` and `skinHunt1` are shared. The new `skinSlaughter0` and `skinSlaughter1` carry the garment and limbs respectively.
5. The resulting body has 1,942 triangles including 116 for the mask. The separate cleaver has 36 triangles. There are 15 bones. `check_source.py` compares the original mask and blade against the Blender loops, checks packed pages and grip, and reimports the GLB. `verify.gd` tests both playback modes, changed grips, the equipped actors in The Tithe, and the separated weapon on death. See `review/` for clay, checker, game captures and results.

The hem uses a closed, skinned volume. On the heel lift a boot can briefly intersect the rear edge. The mesh has no cloth simulation. Screenshots in the review folder document this revision, separate from user approval.

