# Crimson Carnage · Initial frame-time measurements

Godot 4.8 stable 6b1d9928d, Windows, Compatibility OpenGL 3.3, NVIDIA GeForce RTX 4090, driver 610.74. Editor executable running the game in debug mode, minimized window with GPU rendering active, 1920 × 1080 output, dummy audio, VSync and frame cap disabled. Each row covers four seconds in the same yard after 650 ms of warm-up. These wall-clock intervals include simulation and rendering. They do not measure display latency.

| Internal render | Target enemies | Mean frame | Median | 95th percentile | 99th percentile | Frames drawn | Mean draw calls |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 640 × 360 | 5 | 2.19 ms | 2.12 ms | 2.77 ms | 3.64 ms | 1,830 | 471 |
| 640 × 360 | 32 | 3.59 ms | 3.40 ms | 4.96 ms | 5.84 ms | 1,116 | 580 |
| 1920 × 1080 | 5 | 2.36 ms | 2.25 ms | 3.14 ms | 3.69 ms | 1,699 | 471 |
| 1920 × 1080 | 32 | 3.57 ms | 3.40 ms | 4.66 ms | 6.20 ms | 1,122 | 583 |

Every row recorded 47 shots and 24 injected blood bursts in addition to normal action. A defeated enemy can be absent until the next population check. No measured frame in these four samples exceeded 16.67 ms. The playable scene caps rendering at 240 FPS by default.

The similar crowd times at both resolutions suggest that lowering pixel count alone would have little benefit on this machine in this encounter. Before increasing population significantly, profile the pairwise enemy separation loop, per-creature animation updates, collision broad phase and visible draw calls. For larger environments split static geometry along visibility boundaries. Validate on a lower-end GPU and in a longer session before setting a target hardware specification. These results do not rank other engines or predict final campaign performance.

