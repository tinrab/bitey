# UI widgets

Buttons, sliders, lists, tabs, trees, docks, and other parts to use.
A widget is a call that draws itself and returns what happened to it, and the value stays in the game's own world.
Most examples use the widgets of `bitey.ui`; `button` and `vertical_slider` build their own from a box that knows the pointer.

Run one with `just example ui_widgets NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example            | What it shows                                                                      |
| ------------------ | ---------------------------------------------------------------------------------- |
| `button`           | A button with an own look, made from a box                                         |
| `colors`           | Color planes, a slider for each part, swatches, and recent colors                  |
| `counter`          | Two buttons and a number                                                           |
| `dock`             | Panels that split, float, and take tabs from each other                            |
| `gallery`          | Every widget in three themes                                                       |
| `lists`            | One choice, many choices, and ten thousand rows                                    |
| `marks`            | Every mark that widgets use, and a color wheel                                     |
| `menus`            | Menus in menus, tiles, and joined buttons                                          |
| `nodes`            | Boxes with ports, lines pulled between them, and a view that moves                 |
| `number_input`     | Numbers to drag, step, and type, with units, sums, and limits                      |
| `option_menu`      | A menu in a corner that changes a 3D scene                                         |
| `popovers`         | Popovers and hints that hang on a side of a widget and point at it                 |
| `split_pane`       | Panes with dividers to drag, and names that grow with their pane                   |
| `spoken`           | What a screen reader is told, as captions, and an own widget that describes itself |
| `standard_widgets` | The usual widgets with an own theme                                                |
| `tab_navigation`   | Tab, arrows, and gamepads instead of a mouse                                       |
| `tabs`             | Tabs that move, close, scroll, stand upright, and pass from one list to another    |
| `tree`             | Things in things, filled when opened, moved by dragging                            |
| `vertical_slider`  | Upright sliders that snap, and three ways to press beside the knob                 |
| `viewport`         | A 3D view inside a panel                                                           |
| `virtual_keyboard` | Keys on the screen that type into the field with the focus                         |
| `windows`          | Windows and dialogs that move, change size, scroll, and come to the front          |
