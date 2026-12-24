# 3D materials

How surfaces look: blending, metal, glass, decals, and edges.
All meshes and pictures are made in code.

Run one with `just example solid3d_materials NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                          | What it shows                                                                                           |
| -------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `animated_material`              | Color, metal, and roughness of materials that change every frame                                        |
| `anisotropy`                     | Highlights stretched along the brush marks of metal, lacquer, and a turned disc                         |
| `blend_modes`                    | Opaque, mask, alpha, premultiplied, and add side by side, with one alpha for all                        |
| `clearcoat`                      | A layer of varnish over car paint, carbon, and metal, with bumps under or in the varnish                |
| `clustered_decal_maps`           | Decals with normal, metal, and glow pictures that come, fade, and go                                    |
| `clustered_decals`               | Stickers that you place on a turning crate and that turn with it                                        |
| `decal`                          | One picture thrown over a hundred uneven blocks                                                         |
| `decal_modes`                    | Every way a decal mixes, on walls and on glass                                                          |
| `leaves`                         | Leaves and a hung cloth with the sun behind them                                                        |
| `parallax_mapping`               | A height picture that makes flat bricks stand out, in a cheap way and an exact one, beside a normal map |
| `order_independent_transparency` | Panes and rings that cut through each other, sorted whole or in every pixel, with room to choose        |
| `pbr`                            | Balls from smooth to rough and from plain to metal                                                      |
| `sampling`                       | Repeat, mirror, and clamp, smooth and crisp, a picture that turns and moves, and a second UV set        |
| `specular_tint`                  | Colored reflections, for the whole surface or in the cells of a picture                                 |
| `switches`                       | Outlines from back faces, depth bias, multiply, no shadows, no fog, and flipped normals                 |
| `texture`                        | One picture on three sheets that show through each other, two of them tinted                            |
| `transmission`                   | Clear, tinted, and frosted glass that bends what is behind it, also other glass                         |
| `transparency_3d`                | Balls that blend and cubes that are cut away while their alpha changes                                  |
| `wireframe`                      | The edges of all meshes, and meshes with a style of their own                                           |
