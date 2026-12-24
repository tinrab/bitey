# Stress

Scenes with very many of one thing, to see that nothing breaks, runs out of a limit, or grows in memory.
Run one with `just example stress NAME`; without a name, the program lists them.
The last argument is the count, such as `many_cubes 100000`, or `many_cubes picture 12 cubes.png 100000` for a picture without a window.
Sprites, lines, and animated meshes past what one buffer of the GPU can hold are left out, and a printed line says so.

| Example                  | What it shows                                                                |
| ------------------------ | ---------------------------------------------------------------------------- |
| `city`                   | A generated town: houses with lit windows, parks, and moving cars.           |
| `drop_cubes`             | Cubes that fall into a box, with more on every click.                        |
| `many_animated_sprites`  | Sprites that each play a sheet.                                              |
| `many_buttons`           | A wall of buttons under a busy pointer.                                      |
| `many_cameras_lights`    | A grid of cameras around lamps with shadows.                                 |
| `many_components`        | 48 kinds of components on entities that come and go.                         |
| `many_cubes`             | A sphere of cubes around a turning camera.                                   |
| `many_figures`           | Skinned figures that walk and run in rings.                                  |
| `many_gizmos`            | Lines, dashes, and circles drawn anew on every frame.                        |
| `many_glyphs`            | One long block of letters.                                                   |
| `many_gradients`         | Boxes and borders whose gradients change on every frame.                     |
| `many_lights`            | Point lights that drift over a floor.                                        |
| `many_materials`         | Spheres that each have a material of their own.                              |
| `many_meshlet_materials` | Dense balls, drawn by meshlets, that each have a material of their own.      |
| `many_morph_targets`     | Meshes that change between three shapes.                                     |
| `many_sprites`           | Sprites of every size under a moving camera.                                 |
| `many_text2d`            | Turning texts in the world.                                                  |
| `many_text`              | Labels, some of them new on every frame.                                     |
| `text_pipeline`          | Runs of text whose sizes never stay the same.                                |
| `throw_balls`            | Balls that bounce, with more on every click.                                 |
| `transform_hierarchy`    | A wide tree and a long chain of nested transforms.                           |
| `transform_threads`      | Nested transforms that move on one thread and on many, with the same result. |
