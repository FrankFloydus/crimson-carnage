---
name: cc-art-direction
description: Prepare or assess Crimson Carnage game art from visual brief and silhouette to frozen UVs, diffuse baking and Godot review across all asset families.
---

# Crimson Carnage art direction

Confirm the assigned Git root and `config/name="Crimson Carnage"` in `project.godot`. Read `AGENTS.md`, `docs/art-direction.md` and `docs/asset-pipeline.md`. The local example is `authoring/butcher/README.md`. Work in English. Respect the assigned writer for each source and runtime file.

## Preserve and compare

1. Inspect the current instance, its inherited resources, user overrides and source master. Capture a before view at normal play distance. Record the silhouette, scale, palette, one focal detail and protected features in `authoring/<asset>/`. Keep `authoring/.gdignore`.
2. Pick the narrowest applicable workflow. A placement or pose edit preserves geometry and paint. A repaint starts from the frozen charts. For a new asset family test one representative in The Tithe first.
3. Stage conversions outside the live checkout. Compare new and previous versions under the same lighting and camera. Keep editable source, audit results and review frames together.

## Choose the production path

- **Characters and 3D props**. Spend polygons on silhouette, depth, contact surfaces and articulation. Check topology and normals, then inspect clay and flat colors from front, side, rear and three-quarter views. Validate metres, pivots, seams and sockets. In Godot, Y is up and enemies face local +Z from a floor origin.
- **New unique pages**. Follow the packing recipe in `docs/asset-pipeline.md`. Measure area-weighted p10, median and p90 texels per metre, coverage, overlaps and degenerates. Compare with adjacent art. Review a mesh checker, export the real per-corner wire and material regions, and freeze `PackedSource.blend`. Never repack painted charts without regenerating dependent guides and paint.
- **Diffuse and materials**. Keep the approved palette and broad value changes. Place wear at contact points. Use the actual UV guides for underpainting. Preserve region masks and bake to 256 × 256 lossless sRGB with four-pixel extension for the controlled emission workflow. Inspect nearest sampling, gutters and seams. For tiled architecture inspect adjacent pieces and corners.
- **Functional details**. Check grip, recoil and ejection on view weapons. Check sockets, wound UV2, vertex alpha and both playback modes on creatures. Check support height, hover, pivots and collision on items and doors. For flat effects and HUD artwork inspect alpha edges, value separation and scale against working backgrounds.

## Review in engine

Use Godot 4.8 Compatibility at 640 × 360 in the yard and the darker interior. Inspect native and low resolutions where relevant. Check motion, ground contact, seams, haze, texture scale, draw cost and preserved overrides. See `cc-verify` for focused tests. Return a technical pass or specific corrections with evidence. Record user approval only when actually given.
