# 2D

Sprites, tiles, meshes, and text in two dimensions.
All pictures are painted by the examples themselves: `kit.blood` draws a walking figure and a ship pixel by pixel, and `outline.blood` turns outlines into meshes.

A camera with `Projection.Orthographic` that looks along -Z is all it takes: there is no second kind of transform, mesh, or material for 2D.

Run one with `just example flat2d NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                       | What it shows                                                                                 |
| ----------------------------- | --------------------------------------------------------------------------------------------- |
| `shapes`                      | Circles, stars, and other outlines turned into meshes                                         |
| `viewport_to_world`           | The pointer's place in the world, in a camera that covers part of the window                  |
| `bloom_2d`                    | Glowing outlines, with sliders for strength and threshold                                     |
| `draw_order`                  | Sprites, meshes, particles, and lines that lie over each other in one order                   |
| `cpu_draw`                    | A pen that sets single pixels of a picture on every tick                                      |
| `dynamic_mip_generation`      | A picture painted while running, with and without mips                                        |
| `hexagon_map`                 | An island of hexagons with moving water, and a scout who sees six steps far                   |
| `isometric_town`              | People who walk behind and before the houses of a town made of tall tiles                     |
| `mesh2d_alpha_mode`           | The five ways a surface treats alpha, between two other meshes                                |
| `mesh2d_arcs`                 | Sectors and segments of a circle, with their bounds                                           |
| `mesh2d_manual`               | A star built vertex by vertex, with a shader of the game's own                                |
| `mesh2d_repeated_texture`     | UV beyond 1 repeats a picture on a mesh                                                       |
| `mesh2d`                      | A rectangle as a mesh                                                                         |
| `mesh2d_vertex_color_texture` | Colors at the corners, alone and times a texture                                              |
| `move_sprite`                 | Figures that walk and turn around at the edges                                                |
| `pixel_grid_snap`             | A camera that draws on a grid of large pixels, beside one that does not                       |
| `pixel_letters`               | A font that is a picture, with a dialog that appears letter by letter                         |
| `rotate_to_cursor`            | A fleet that faces the pointer                                                                |
| `rotation`                    | Ships that turn at once or at a limited speed                                                 |
| `sprite_animation`            | A key press plays a clip once                                                                 |
| `sprite_flipping`             | One walk, mirrored both ways                                                                  |
| `sprite`                      | One small picture, drawn in code and shown large                                              |
| `sprite_scale`                | A picture fitted into, cropped to, and stretched over an area                                 |
| `frame_sheets`                | Slimes from a sheet of trimmed frames and from a layered drawing, with a time for every frame |
| `sprite_sheet`                | A walk cycle from one sheet of frames                                                         |
| `sprite_slice`                | A border that keeps its corners at every size                                                 |
| `sprite_tile`                 | One tile repeated over a growing area                                                         |
| `text2d`                      | Text that moves, turns, and grows, wraps in a box, and stands behind a sprite                 |
| `text_zoom`                   | Text that stays sharp however close the camera comes                                          |
| `texture_atlas`               | Small pictures packed into one, with and without padding                                      |
| `tilemap_chunk_orientation`   | Tiles turned and mirrored, with a color or an alpha for each                                  |
| `tile_files`                  | An island read from the files of a map editor, with its objects and moving water              |
| `tile_platforms`              | A runner on solid tiles, ledges, slopes, and steps                                            |
| `tilemap_chunk`               | Land, water that moves by itself, and a pointer that digs and plants                          |
| `transparency_2d`             | See-through sprites, sorted by order                                                          |
| `wireframe_2d`                | The edges of flat meshes, switched for all or set for one                                     |
| `drawing`                     | A drawing from svg as a mesh with moving parts, and as a picture                              |
| `paths`                       | Filled paths with holes and curves, and strokes with joints, ends, and dashes                 |
| `lit_cave`                    | A cave with torches, a lamp, normal maps, and soft shadows from its walls                     |
| `sprite_effects`              | Flash, outline, glow, dissolve, a palette, and an effect of the game's own                    |
| `scrolling`                   | Hills that repeat and drift by themselves                                                     |
| `sprite_clip`                 | Sprites cut to ovals, round boxes, holes, and sweeps                                          |
| `camera_framing`              | Six ways a camera fits a play area into its part of the window                                |
| `particles`                   | Pictures, sheets, turning, and shapes that particles start from                               |
| `blend_space`                 | See-through sprites blended as light, as sRGB, and as Oklab                                   |
| `hidden_groups`               | Every flat kind under a hidden parent, with parts that stay shown                             |
