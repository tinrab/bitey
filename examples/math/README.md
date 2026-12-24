# Math

Shapes, curves, random points, and colors, from the folders `math`, `shapes`, `curve`, `random`, and `color` of `pkg/bitey`.

Run one with `just example math NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example      | What it shows                                                                                                                                                                                                                              |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `overlaps`   | A circle, a turned box, or a ray against shapes in 2D, with the distance and the way out                                                                                                                                                   |
| `outlines`   | Circle caps, sectors, rhombuses, regular polygons, triangles, and stars: closest points, random points on the edge, and outlines moved inward                                                                                              |
| `sweeps`     | Moving circles, boxes, and capsules that stop where they first touch a wall                                                                                                                                                                |
| `splines`    | Catmull-Rom, cardinal, Bezier, and B-spline curves with their acceleration, through points that the pointer moves and adds                                                                                                                 |
| `heart`      | A shape of our own with an outline, an area, bounds, and a solid mesh                                                                                                                                                                      |
| `sampling`   | Random points inside ten shapes and on their surface, a mesh among them                                                                                                                                                                    |
| `colors`     | Ramps by how they mix, the hues of several color spaces, one color changed step by step, and a named palette                                                                                                                               |
| `keys`       | Curves of values with an ease on every part, reversed, repeated, joined, and mapped                                                                                                                                                        |
| `solids`     | Rays against a torus, a cut cone, a tetrahedron, and a capsule, and boxes that fall until they touch                                                                                                                                       |
| `cells`      | Rectangles of whole cells, compass directions, aspect ratios, floats that sort, turns in any order of axes, small matrices, vectors of small and large whole numbers, comparisons by part, and the colors of a screen of your own, printed |
| `primitives` | The engine's solids, each as a mesh and as lines                                                                                                                                                                                           |
