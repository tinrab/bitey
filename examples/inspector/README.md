# Inspector

Look at the entities of a game, change them while it runs, and build levels.

Run one with `just example inspector NAME`; without a name, the program lists them.
Add `picture 60 out.png` to one that draws, and it draws 60 frames without a window and keeps the last one.

| Example                  | What it shows                                                                                                                                          |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `custom_inspector_panel` | The inspector beside tabs of the game's own, one of which plots a spinning cube.                                                                       |
| `level_editor`           | A level that is opened, changed, played, and saved in the inspector.                                                                                   |
| `local_inspector`        | Three critters whose fields have ranges, units, choices, and lists, whose systems run one by one, and that do a trick when the World tab sends a poke. |
| `remote_inspector`       | The same inspector for another program, through its port.                                                                                              |

`remote_inspector window PORT` looks at a program that listens on that port, such as `remote server`; without a port it starts one of its own.

## In the inspector

- Click something to pick it, click again for what is behind it, hold Shift to pick more, or drag a frame around things.
- The arrows, rings, and boxes on what is picked move, turn, and size it; W, E, and R choose between them, and Control snaps.
- Fly looks from anywhere: hold the right button to look, and move with W, A, S, D, Q, and E; F goes to what is picked.
- Ctrl+Z and Ctrl+Shift+Z undo and redo, Ctrl+D copies, Delete deletes, and Ctrl+S saves the level.
- F8 pauses and goes on, and F10 runs one tick.
- The Acts tab lists what waits for events, and an event queue in the World tab has a button that sends one.
- The search field takes words that name a part or resemble a name, `!word` leaves out, and `#12` is an entity's number.
- A right click on the name of a value copies it, pastes over it, or sets it back.

A game loads a level with `bitey.content.read_scene` and `bitey.content.spawn_scene`; `examples/rover` starts from one.
A level holds every entity, the materials made in the inspector, and the values of the World tab that were changed.
