# Remote control

Another program reads and changes a running game.
A game listens only when it opens `bitey.tools.Remote`, and then only on 127.0.0.1; every line is a JSON request, and `{"do":"help"}` lists them.
The port also answers HTTP: the body of a `POST` is one request, and `watch` and `observe` answer with a stream of events.
A request names an entity by its number or by its names, such as `player/arm`.

Run one with `just example remote NAME`; without a name, the program lists them.

| Example      | What it shows                                                                                                                                                                                                                      |
| ------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `server`     | A small world that listens on a port; `just ask PORT help` lists what it can be asked.                                                                                                                                             |
| `client`     | Finds entities by their parts and names, writes, watches, steps, spawns, sends an event and hears it pass, calls functions by name, and reads the log, the systems, and their times. Without a port it starts a server of its own. |
| `tested_app` | A button that moves every five seconds and says where it is.                                                                                                                                                                       |
| `tester`     | Starts that app, takes screenshots, clicks the button by the text on it, presses it with the keyboard, and checks the count.                                                                                                       |

Without a port, `server` and `tested_app` take a free one and print it.
`tested_app` draws off screen, as it would on a build machine.
