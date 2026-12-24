# Overlays

Tools that a game shows while it is being made.

Run one with `just example overlays NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example               | What it shows                                                                                                                                                                             |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `debug_views`         | Twelve cameras on one scene: the picture, normals, depth, roughness, motion, occlusion, overdraw, lights in each cluster, base color, metal, own light, and the depth that culling reads. |
| `diagnostics_overlay` | The engine's overlay: frame time, numbers of the game, memory, the slowest parts of the frame, and warnings from the log.                                                                 |
| `fps_overlay`         | A large frame counter with a graph and colors for good and bad, made by the game itself.                                                                                                  |
| `gpu_limits`          | What the fullest passes bind, next to what a browser allows, and what happens without the features that the GPU lacks; `BITEY_GPU=browser` starts the build for browsers.                 |
| `gpu_times`           | How long the GPU spends on each pass, measured by its own clock, with bloom and occlusion to switch.                                                                                      |
| `gpus`                | Prints the GPUs of this machine with their kind and driver; `gpus NAME` chooses the one whose name holds that text, as a game's settings would.                                           |
| `infinite_grid`       | A ground without an end, with cells that change size.                                                                                                                                     |
| `infinite_grid_2d`    | Paper without an end, which adds and drops lines while it zooms.                                                                                                                          |
| `schedule_data`       | Prints the systems of a game as JSON: how much each reads and writes, and which ones it has to wait for.                                                                                  |
