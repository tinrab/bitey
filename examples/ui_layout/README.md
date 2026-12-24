# UI layout

The interface is rebuilt every frame from rows, columns, grids, and stacks, and each box says how it is placed.

Run one with `just example ui_layout NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                            | What it shows                                                                                      |
| ---------------------------------- | -------------------------------------------------------------------------------------------------- |
| `anchor_layout`                    | Nine boxes pinned to the edges and the middle of the screen                                        |
| `blur_behind`                      | Panels of frosted glass, which blur what lies behind them                                          |
| `borders`                          | A width for each side, a radius for each corner, eight kinds of lines, and outlines                |
| `box_shadow`                       | Several shadows of one box, inside and outside, with sliders for every number                      |
| `directional_navigation`           | Arrows and pads move the focus to the nearest box, wherever the boxes are                          |
| `directional_navigation_overrides` | Neighbors named by hand: lines that go on, swapped ways, and blocked ones                          |
| `display_and_visibility`           | Unseen is alpha 0 and keeps its room; gone is a call that isn't made                               |
| `drag_to_scroll`                   | A large map pulled with the pointer                                                                |
| `fingers`                          | A list that a finger pulls and that glides on, and menus that open under a held finger             |
| `fixed_node`                       | A layer made inside a list that neither scrolls nor is cut with it                                 |
| `flex_layout`                      | Three tiles placed along and across a row, and six ways to share the room between them             |
| `ghost_nodes`                      | A function adds buttons to whatever box is open, so a group needs no node                          |
| `gradients`                        | Lines, circles, and cones, on boxes and borders, in nine ways to mix colors                        |
| `grid`                             | A page with a header, a grid with wider cells, a sidebar, a footer, and a dialog                   |
| `icons`                            | Paths filled and drawn as lines, sharp at every size                                               |
| `image_node`                       | A picture as it is, tinted, a part of it, and round with a border                                  |
| `image_node_resizing`              | Five ways to fit a picture into a box                                                              |
| `kept_parts`                       | Twelve parts that are made again only when their number changes                                    |
| `named_grid`                       | Five boxes that name their areas, on two maps of words                                             |
| `overflow`                         | A picture larger than its box: not cut, cut, and cut one way only                                  |
| `overflow_clip_margin`             | A cut that reaches past the frame, stops before it, or follows round corners                       |
| `overflow_debug`                   | Moved, turned, and scaled pictures and text inside boxes that cut them                             |
| `overflow_transform`               | Turning boxes that cut each other                                                                  |
| `own_place`                        | Letters on one line, own places and margins, columns that wrap, and headers that stay              |
| `render_ui_to_texture`             | An interface on the sides of a cube that still takes clicks                                        |
| `scroll`                           | Lists down, sideways, both ways with headers that stay, and inside each other                      |
| `scrollbars`                       | Bars with another look, and a bar of the example's own                                             |
| `size_constraints`                 | Least and most widths beside flexible bars                                                         |
| `stacked_gradients`                | Gradients that shine through one another in one box                                                |
| `transparency_ui`                  | See-through boxes, see-through text, and whole groups that fade as one                             |
| `ui_drag_and_drop`                 | Icons that swap places in a bag                                                                    |
| `ui_material`                      | Gauges filled by a shader of the example's own                                                     |
| `ui_scaling`                       | One zoom for the whole interface                                                                   |
| `ui_target_camera`                 | A split screen with a display over each half                                                       |
| `ui_texture_atlas`                 | Icons that share one image, each a rectangle of it                                                 |
| `ui_texture_atlas_slice`           | Sliced frames taken from the cells of an atlas                                                     |
| `ui_texture_slice`                 | Buttons whose corners keep their size                                                              |
| `ui_texture_slice_flip_and_tile`   | Edges that repeat instead of stretching, and mirrored pictures                                     |
| `ui_transform`                     | A box with buttons that is turned and scaled without a change to the layout                        |
| `vector_picture`                   | An SVG drawing that is sharp at every size and knows the part under the pointer                    |
| `window_fallthrough`               | A clear window that lets clicks through to what lies below it                                      |
| `wrapping`                         | Rows that wrap, as many columns as fit, spans, shares of the room, and boxes that keep their shape |
| `z_index`                          | Sheets that say their height, and a layer that lies above everything                               |
