# Shaders

Run one with `just example shaders NAME`.
`just example shaders NAME picture 60 FILE.png` draws 60 frames without a window and keeps the last one.

There are two ways to give the renderer code of your own:

- A **material kind** adds up to three WGSL functions to the materials of the engine: `surface` says what the light meets, `displace` moves vertices, and `shade` replaces the lighting.
  Its row is a struct that derives `bitey.gpu.Row`, and each material has one.
  Start with `shader_material`.
- A **game pass** adds a step of your own to a stage of the frame: a pass over the whole screen, a compute shader, or draws.
  It lists what it binds, such as the picture so far, the depth, or a buffer, and the renderer makes the copies, groups, and pipelines.
  Start with `custom_post_processing`, or with `compute_shader_game_of_life` for compute.
  At the stage `Surfaces`, a pass writes into what a deferred camera keeps for each pixel; start with `deferred_raymarch`.

Both work in forward and deferred cameras.
A kind whose `shade` reads what a deferred camera doesn't keep, such as `uv`, is drawn forward there by itself, and `forward: true` asks for it.

`kit.blood` paints the textures.

| Example                               | What it shows                                                                                                                               |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `animate_shader`                      | A surface that moves with `view.time`.                                                                                                      |
| `array_texture`                       | Four pictures of different sizes in one material, and each object picks one by its number.                                                  |
| `automatic_instancing`                | 9,216 cubes with one mesh and one material become one draw, and a picture colors them.                                                      |
| `compute_shader_game_of_life`         | A compute shader that writes cells to a buffer and a texture, and a material that shows the texture.                                        |
| `deferred_raymarch`                   | Shapes that a pass finds along each ray and writes into the G-buffer of a deferred camera, so lights and shadows fall on them as on meshes. |
| `extended_material`                   | `standard_surface` and `full_lighting` called from the game's code, to change what goes in and what comes out.                              |
| `fallback_image`                      | What a material shows without an image, and with one that failed to load.                                                                   |
| `gpu_component_array_buffer`          | A row in one buffer for each object, while objects come and go.                                                                             |
| `gpu_readback`                        | Buoys that float where a compute shader says; `Gpu.ask_buffer` asks for its answer, and no frame waits for it.                              |
| `height_map`                          | A flat mesh that a picture lifts into hills in the vertex stage, with the slopes and shadows that belong to them                            |
| `pipeline_constants`                  | One shader built with three values of a constant, which is part of its text.                                                                |
| `pipeline_warming`                    | Twelve material kinds whose pipelines are built on threads behind a bar, with `renderer.warm_some`.                                         |
| `shader_defs`                         | One shader built four times with different `conditions` for its `#if` lines.                                                                |
| `shader_material`                     | A material for each of `surface`, `displace`, and `shade`.                                                                                  |
| `shader_material_2d`                  | Cards with round corners and moving ink in front of a flat camera.                                                                          |
| `shader_material_screenspace_texture` | A texture that stays fixed to the screen while the object turns.                                                                            |
| `kind_state`                          | An outline and a glow through walls, made by culling, depth, and blending of a material kind.                                               |
| `kind_portals`                        | Four rooms in the same box, each seen only through its own side, by the stencil of a material kind.                                         |
| `shader_prepass`                      | Depth, normals, roughness, motion, and the depth of the last frame, read by a pass of the game.                                             |
| `stencil`                             | Outlines of chosen shapes, from marks that one pass leaves in a stencil for the next.                                                       |
| `compiled`                            | A print of ink dots and a marble ball, by GLSL shaders that `just generate spirv` turned into SPIR-V.                                       |
| `sprite_material`                     | A pond and poisoned frogs: sprites with shaders of their own, sorted among plain ones.                                                      |
| `storage_buffer`                      | Colors in a buffer of a material kind that the game writes every frame.                                                                     |
| `volume_image`                        | An image with width, height, and depth, bound to a pass that looks every color up in it.                                                    |
| `compute_mesh`                        | A mesh whose vertices are written by a compute shader and never leave the GPU.                                                              |
| `custom_post_processing`              | A pass over the whole screen that bends the picture and splits its colors.                                                                  |
| `custom_render_phase`                 | Chosen objects drawn a second time, where walls hide them.                                                                                  |
| `custom_shader_instancing`            | 30,000 stars in one draw, from a buffer that isn't in the world.                                                                            |
| `custom_vertex_attribute`             | Grass whose blades carry how far they bend and how they are painted.                                                                        |
| `manual_material`                     | A row written in WGSL by hand, whose words the game packs itself.                                                                           |
| `mesh_shader_intro`                   | A meadow whose every blade is made by a mesh shader, for GPUs that have them.                                                               |
| `render_depth_to_texture`             | A map drawn from the depth of a second camera.                                                                                              |

A material kind can bind textures of its own.
Where a shader may read only 16, as in many browsers, each one takes the place of one of the material's own images, which then come from a shared array of at most 1,024 pixels a side.
Up to five fit.
