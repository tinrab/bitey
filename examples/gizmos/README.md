# Gizmos

Shapes, text, grids, and handles that are drawn anew each frame, from `pkg/render/gizmo` and `pkg/render/text/letters.blood`.

Run one with `just example gizmos NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example   | What it shows                                                                                                                                      |
| --------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| `lines2d` | Shapes from lines in 2D, rounded boxes with a radius for each corner, and pens with a width, round ends, dashes, and dots                          |
| `text2d`  | Forty-eight labels in three fonts that change each frame                                                                                           |
| `lines3d` | Shapes from lines in 3D, a drawing that is kept and placed again, and lines through everything                                                     |
| `text3d`  | Text that is fixed in the world, that faces the camera, and that keeps its size in pixels                                                          |
| `anchors` | Which part of a text sits on its point                                                                                                             |
| `axes`    | The axes and the bounds of tumbling boxes                                                                                                          |
| `lights`  | The reach of point, spot, and directional lights, in the color of each light or of its kind                                                        |
| `glyphs`  | Every printable ASCII character of the built-in fonts                                                                                              |
| `handles` | Moving, turning, and sizing a box with the pointer, with snapping, along the axes of the world or the box, at a size on the screen or in the world |
| `grids`   | An endless grid on the ground, and one behind a flat map that changes its cells as the map zooms                                                   |
| `joints`  | How lines meet, dashes that move or grow with the width, and groups of lines with a switch                                                         |
| `kept`    | A contour map that stays on the graphics card, drawn three times with three widths                                                                 |
