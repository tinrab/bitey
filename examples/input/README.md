# Input

Keyboard, mouse, gamepads, touch, and text.

`engine.input` answers what is held and what was just pressed, and a system that runs in ticks never misses a press.
`Example.hear` gets the events themselves before anything used them, for the few programs that need their order.

Run one with `just example input NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example              | What it shows                                                                                        |
| -------------------- | ---------------------------------------------------------------------------------------------------- |
| `button_prompts`     | Pictures and names of the buttons on the player's own device                                         |
| `char_input_events`  | Typed text, character by character, after the keyboard layout                                        |
| `gamepad_input`      | Sticks with a dead zone, buttons, triggers, and sixteen slots for pads that come and go              |
| `gamepad_rumble`     | Both motors of a gamepad, how strong and for how long                                                |
| `gestures`           | Two fingers that pinch, turn, and drag, and a double tap                                             |
| `input_events`       | One list with every raw event of every device, in order                                              |
| `keyboard_input`     | A keyboard whose held keys glow                                                                      |
| `keyboard_modifiers` | Chords such as Ctrl+Shift+S, and what a held Shift does to a plain key                               |
| `many_mice`          | Several mice and keyboards, each on its own                                                          |
| `motions`            | Moves such as down, forward, punch, and the exact moment of every press                              |
| `mouse_grab`         | Hold and hide the cursor to look around, and let it go again                                         |
| `mouse_input`        | Buttons, movement, and the wheel, in notches or sliding smoothly                                     |
| `pad_extras`         | Aiming by turning the pad, its touchpad, light, battery, and triggers, and a dead zone of your own   |
| `pen_drawing`        | A pen that draws with pressure and tilt, and an eraser                                               |
| `touch_input`        | Fingers going down, moving, lifting, and being cancelled                                             |
| `two_players`        | A map of actions for each player, a menu with its own keys, two buttons as one chord, and a conflict |
| `wheel_and_sticks`   | A steering wheel with pedals that pulls back and shakes                                              |
