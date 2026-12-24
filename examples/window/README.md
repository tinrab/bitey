# Windows

What a program can ask of its windows, and what they tell it.

`engine.window` is a plain value: a game writes the fields it wants, and the host brings the real window in line once a frame.
What the system changes, such as the size, comes back through events and lands in the same fields.
A window that rests with `engine.window.wait` is woken by any event, and by `bitey.host.wake_loop()`, which any thread may call.
`engine.windows` holds any further windows, each with its own input.

Run one with `just example window NAME`; without a name, the program lists them.
Add `picture 60 out.png` to draw 60 frames without a window and keep the last one.

| Example                      | What it shows                                                                    |
| ---------------------------- | -------------------------------------------------------------------------------- |
| `bright_display`             | Light brighter than white, in the color space you choose, where it can be shown  |
| `clear_color`                | The color a camera clears with, and a smooth change to another                   |
| `clipboard_pictures`         | Pictures copied to other programs and pasted from them                           |
| `custom_cursor_image`        | A cursor from the game's own picture, animated                                   |
| `file_dialogs`               | The system's dialogs for opening, saving, and folders                            |
| `framepace`                  | A limit on the frames of a second, and how even they are                         |
| `low_power`                  | A program that sleeps until something happens, and a strip that marks its frames |
| `monitor_info`               | Every monitor with its place, scale, and modes                                   |
| `multi_window_text`          | Sharp text and a button in two windows of different scale                        |
| `multiple_windows`           | One world seen by a camera in each window                                        |
| `persisting_window_settings` | A window that opens where it was closed                                          |
| `pointer_place`              | Whether the pointer is inside, moving it, and a covered window                   |
| `scale_factor_override`      | A scale chosen by the game instead of the system                                 |
| `screen_recording`           | A video with its sound through `ffmpeg`, or a `.y4m` file without it             |
| `screenshot`                 | Pictures saved to files, and shown again                                         |
| `system_theme`               | A picture that follows the light or dark setting of the system                   |
| `transparent_window`         | Shapes that float over the desktop without a window around them                  |
| `window_drag_move`           | A title bar and edges drawn by the game that move and resize the window          |
| `window_resizing`            | Sizes the game sets, and the sizes it is told                                    |
| `window_settings`            | One panel for the frame, the limits, the sync, the level, and all 34 cursors     |
| `window_signs`               | The icon, progress in the taskbar, title buttons, and asking for attention       |
