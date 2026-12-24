# Usage

Common parts of a game, each small enough to copy.

Run one with `just example usage NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example    | What it shows                                                                                        |
| ---------- | ---------------------------------------------------------------------------------------------------- |
| `culling`  | The frustum of one camera drawn in the view of another, with every object marked as seen or skipped. |
| `duel`     | Four spells with cooldowns, on buttons and keys, against slimes; it can be won and lost.             |
| `herbs`    | A fuzzy search with the matching letters marked, a basket, and keys to choose.                       |
| `mossling` | Making a character: a name, sliders, colors, ears, hats, and a live model in 3D.                     |
| `pond`     | Context menus with submenus, for the background and for each thing under the pointer.                |
