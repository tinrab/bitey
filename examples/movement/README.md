# Movement

Run one with `just example movement NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                     | What it shows                                                                                                              |
| --------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `long_flight`               | A flight of 1,000 km with cells and an origin that follows the camera, with smoke that stays whole when the origin moves   |
| `physics_in_fixed_timestep` | Moving in fixed ticks from input that no tick misses, with the engine blending what is drawn, and a camera that follows it |
| `smooth_follow`             | A ball that trails another one, equally smooth at any tick rate                                                            |
