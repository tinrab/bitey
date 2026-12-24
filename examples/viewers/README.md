# Viewers

Small programs that help while making a game.

Run one with `just example viewers NAME`; without a name, the program lists them.
Add `picture 60 out.png` to one that draws, and it draws 60 frames without a window and keeps the last one.

| Example          | What it shows                                                      |
| ---------------- | ------------------------------------------------------------------ |
| `gamepad_viewer` | Every stick, trigger, and button of a gamepad, with exact values.  |
| `scene_viewer`   | A glTF model with its clips, shapes, bounds, wireframe, and light. |

`scene_viewer window FILE.glb` opens a file; without one it shows a toy whose file is made in code.
