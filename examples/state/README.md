# States

Run one with `just example state NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example              | What it shows                                                                                |
| -------------------- | -------------------------------------------------------------------------------------------- |
| `computed_states`    | States that are functions of other states, with their own beginning, end, and entities       |
| `custom_transitions` | A screen that starts again from itself, told apart from a first start                        |
| `states`             | A menu and a game, and a ship that is tied to the game and goes when it is left              |
| `sub_states`         | A pause that exists only while playing, stops game time, and has a curtain that goes with it |
