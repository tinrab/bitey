# 3D

Scenes, cameras, meshes, and lights in 3D.

Every mesh, picture, and sky is made in code.

Run one with `just example solid3d NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                  | What it shows                                                                                    |
| ------------------------ | ------------------------------------------------------------------------------------------------ |
| `area_lights`            | Two tubes and a screen that light a glossy floor                                                 |
| `baked_light`            | Baked bounces under a live lamp, and a ball lit by both                                          |
| `billboard`              | Sprites and a mesh that turn toward the camera by themselves                                     |
| `camera_sub_view`        | Three cameras that each draw a third of one wide view, and one that draws a sharp detail         |
| `clear_shadows`          | Sheets and glass whose shadows are as dark as they cover                                         |
| `contact_shadows`        | Pebbles that sit on the ground, by a search in the picture that one can tune                     |
| `generate_custom_mesh`   | A crate built vertex by vertex, whose uv changes while it runs                                   |
| `lighting`               | A sun, a spot light and three moving bulbs, and a real camera                                    |
| `hidden_parts`           | A robot whose arm hides with all below it, and a corner whose decal, fog, lamp, and probe hide   |
| `irradiance_volumes`     | Balls that move through a volume of baked light                                                  |
| `lightmaps`              | A room whose light the GPU bakes at the start, bounces included                                  |
| `light_probe_blending`   | Two balls that move from one room into the next, with a fade for each axis                       |
| `light_layers`           | Twenty lamps in one place that light different things, on layers of their own                    |
| `light_textures`         | Stained glass, a paper lantern, and leaves before three lights                                   |
| `lines`                  | Lines of any color and width, written every frame                                                |
| `mesh_ray_cast`          | A laser that bounces between meshes                                                              |
| `meshlet`                | A field of dense shapes that the GPU cuts down to what a pixel can show                          |
| `mirror`                 | A second camera whose picture is a mirror                                                        |
| `occlusion_culling`      | Six thousand cubes around a large one: how many are in view, and how many are drawn              |
| `orthographic`           | A little town without perspective                                                                |
| `paper_forest`           | Cut-out trees that take light and cast shadows                                                   |
| `parenting`              | Planets and moons that follow their parents                                                      |
| `reflection_probes`      | Balls lit by a picture, by the computed sky, by three colors, or by one                          |
| `render_to_texture`      | A cube that shows what another camera sees                                                       |
| `room_reflections`       | A floor and balls whose reflections meet the walls of the room                                   |
| `rotate_environment_map` | A sky and its sun that turn together, or a still sky under a light that turns                    |
| `scene`                  | A cube on a plate under a lamp and the sun                                                       |
| `shadow_biases`          | Shadow maps of four sizes in low sun, their cascades, and the biases of the light                |
| `shadow_caster_receiver` | Objects that cast no shadow, or receive none                                                     |
| `shapes`                 | Every mesh the engine can make, with a picture drawn in code                                     |
| `skybox`                 | An evening sky drawn in code, stored in five ways                                                |
| `soft_lights`            | A glowing panel and a globe whose shadows widen with distance                                    |
| `split_screen`           | Four cameras, each in its quarter of the window                                                  |
| `spotlight`              | Twelve sweeping spot lights with shadows, that shine out of closed cases                         |
| `two_passes`             | A second camera that draws a compass over the first picture, with the same tone curve or without |
| `vertex_colors`          | Colors that come from the mesh and not from the material                                         |
| `viewport_to_world`      | A marker on the floor under the pointer                                                          |
| `visibility_range`       | A forest whose trees grow simpler with distance, up to where the camera sees                     |
| `extrusions`             | Paths with depth, turned shapes, tubes, and meshes of lines and points                           |
