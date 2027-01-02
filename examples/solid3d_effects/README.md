# 3D effects

What happens to the picture after the meshes are drawn: sky, fog, lens, and color.
All meshes and pictures are made in code.

`blur` isn't built into the engine: it is a filter that the example writes in WGSL and gives to `show`, which adds it as a pass of the game.

Run one with `just example solid3d_effects NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example              | What it shows                                                                                                                      |
| -------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `anti_aliasing`      | Thin bars and rings with every way to smooth edges, DLSS too, more samples in a pixel, a smaller or larger picture, and sharpening |
| `atmosphere`         | A sky, and light on the hills, that follow the sun through the day, on five planets                                                |
| `atmospheric_fog`    | Haze that hides far hills and lies in the valleys                                                                                  |
| `auto_exposure`      | An eye that gets used to dark and bright places, beside a screen that keeps its brightness                                         |
| `bloom_3d`           | Bright balls that glow into the dark around them                                                                                   |
| `blur`               | Two panes that blur the picture behind them, in three ways                                                                         |
| `color_grading`      | The same view as it is and graded, with controls for shadows, middle, and lights                                                   |
| `deferred_rendering` | The same scene in a forward and in a deferred camera, and what the deferred one keeps for each pixel                               |
| `depth_of_field`     | A lens that is sharp at one distance, with soft, round, and six-sided blur                                                         |
| `fog`                | Fog around a pyramid, with how far one sees, how each color fades, its start, height, and color                                    |
| `fog_volumes`        | A cloud from a picture made in code, glowing embers, and drifting mist, each in a box of its own                                   |
| `frame_generation`   | DLSS frame generation, with a graph of rendered and displayed frames                                                               |
| `motion_blur`        | Carts on a track that smear along their way, and a jump of the camera that does not                                                |
| `post_processing`    | Color fringes, dark corners, and bent lines from the camera's lens                                                                 |
| `scrolling_fog`      | Patches of fog that drift with the wind past three street lamps                                                                    |
| `ssao`               | Dark corners between blocks that have only ambient light, at four levels                                                           |
| `ssr`                | A dark pool that reflects the columns behind it, smooth or rough                                                                   |
| `tonemapping`        | The same bright colors and lit balls through each of the nine tone curves                                                          |
| `volumetric_fog`     | Shafts of sunlight, a fire, and a blue lamp in the dusty air of a hall                                                             |
