# Transforms

Moving, turning, and sizing things, from `pkg/bitey/math/transform.blood` and `pkg/bitey/transform`.

Run one with `just example transforms NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example       | What it shows                                                                                         |
| ------------- | ----------------------------------------------------------------------------------------------------- |
| `rotation`    | Turning around the world's axis and around a thing's own axes                                         |
| `align`       | Pointing the nose along one direction and the fin as near as possible to another                      |
| `scale`       | Growing along one axis after the other                                                                |
| `orbit`       | A ship that flies forward, turns toward the center, and grows with the distance, with a moon attached |
| `translation` | Going to a place and back at a steady speed                                                           |
