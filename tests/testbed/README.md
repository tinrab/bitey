# Testbed

One program for each area of the engine that steps through many small scenes, to look at after a change.
Run one with `just example testbed NAME`; without a name, the program lists them.
Space or Right shows the next scene, and Left the one before.
With `picture 0 out.png` each program saves one picture for every scene, such as `out-shapes.png`.

| Example | What it shows                                          |
| ------- | ------------------------------------------------------ |
| `flat`  | Sprites, shapes, tiles, and gizmos in 2D.              |
| `solid` | Lights, materials, models, and effects in 3D.          |
| `text`  | Sizes, fonts, wrapping, runs, and carets.              |
| `tools` | Buttons, fields, tables, trees, docks, and plots.      |
| `ui`    | Boxes, grids, scrolling, pictures, layers, and themes. |
