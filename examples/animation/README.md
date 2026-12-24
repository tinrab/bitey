# Animation

The creature comes from the package `models`, which builds its mesh, skeleton and clips in code.

Run one with `just example animation NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                 | What it shows                                                                                   |
| ----------------------- | ----------------------------------------------------------------------------------------------- |
| `animated_fields`       | A clip that changes a light, a material, the camera's zoom and the air, each named by its path. |
| `animated_mesh_control` | Choosing, fading, slowing and pausing clips, and one that plays once.                           |
| `animated_mesh_events`  | Footprints and dust where the walk says that a foot lands.                                      |
| `animated_mesh`         | A creature with a skeleton walks in place.                                                      |
| `animated_transform`    | A clip written in code that moves, turns and scales plain nodes.                                |
| `animated_ui`           | A clip that moves the fields of the game's own letters, and a panel on a spring.                |
| `animation_events`      | A hammer whose swing tells the game when it strikes.                                            |
| `animation_masks`       | Legs, head and tail each play a clip of their own.                                              |
| `blend_graph`           | Idle, walk and run blended by speed, with a glance added on top.                                |
| `color_animation`       | The way between two colors in five color spaces.                                                |
| `custom_skinned_mesh`   | A mesh, its joints and its weights made in code, and bones moved by the game.                   |
| `eased_motion`          | A cube that starts and stops softly between corners.                                            |
| `easing_functions`      | Every easing function as a curve.                                                               |
| `graph_file`            | States, blends and masks read from a text file, which can change while the program runs.        |
| `long_skeleton`         | A serpent of 400 joints, eight for each vertex, that swims by a clip made from functions.       |
| `morph_targets`         | A face that smiles, blinks and gasps, with the names of its shapes.                             |
| `reach_and_look`        | Hooves that stay on moving steps, and a head that follows a light.                              |
| `root_motion`           | Clips that carry a creature along its path, and how far it went.                                |
| `shared_clips`          | One walk fitted to bodies with other names and longer or shorter legs.                          |
