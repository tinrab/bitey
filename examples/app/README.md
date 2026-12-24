# App

How a game owns its main loop.

Run one with `just example app NAME`; without a name, the program lists them.
Add `picture 60 out.png` to one that draws, and it draws 60 frames without a window and keeps the last one.

| Example                               | What it shows                                                                                                                  |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `clean_stop`                          | Ctrl-C, or a stop from the system, ends the loop, and the program still cleans up.                                             |
| `crash`                               | The game runs under a watcher that names the system that crashed, writes a report, and starts it again from the last autosave. |
| `custom_loop`                         | Every line of the standard input is one tick.                                                                                  |
| `drag_and_drop`                       | Files dropped on the window.                                                                                                   |
| `empty`                               | The smallest world and loop, which needs no window, driver, or thread.                                                         |
| `empty_defaults`                      | A window with every part of the engine and nothing in it.                                                                      |
| `externally_driven_headless_renderer` | Other code decides when a picture is taken, after how much time, and at which size.                                            |
| `headless`                            | A server loop, once as fast as it goes and once at 30 ticks a second.                                                          |
| `headless_renderer`                   | Draws without a window and writes pictures.                                                                                    |
| `log_layers`                          | Layers over the standard streams number the log lines and drop the quiet ones.                                                 |
| `log_layers_ecs`                      | A panel that shows the log, which is part of the world.                                                                        |
| `logs`                                | Levels, targets, and the ring of recent lines.                                                                                 |
| `no_renderer`                         | The whole frame runs with stand-ins for the platform and the GPU.                                                              |
| `plugin`                              | A plugin is a nested world with its own settings, events, and systems.                                                         |
| `plugin_group`                        | A plugin made of two plugins, one of which can be switched off.                                                                |
| `render_recovery`                     | Drawing goes on after a broken shader, a wrong write, and a lost GPU.                                                          |
| `return_after_run`                    | The game is a function that returns a value.                                                                                   |
| `settings`                            | Choices that outlive the program, also when a player edits the file badly.                                                     |
| `thread_pool_resources`               | A layer decides how many threads the systems use, and the result stays the same.                                               |

`headless_renderer`, `externally_driven_headless_renderer`, and `render_recovery` take the folder for their pictures; without it they write to `build/pictures`.
`settings` works in a temporary folder; a game asks `bitey.Folders.of` for the player's folder instead.
