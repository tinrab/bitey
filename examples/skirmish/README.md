# skirmish

A small strategy game: dig ore, train troopers, and tear down the camp of the raiders before their waves reach your base.
Run it with `just example skirmish`, or faster with `just example-release skirmish`.

| Example    | What it shows                                                                                                                   |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------- |
| `skirmish` | A whole game out of three nested worlds, with orders, waves, a small map, positioned sound, saving, and a test that replays it. |

| Key                      | What it does                                                                              |
| ------------------------ | ----------------------------------------------------------------------------------------- |
| Left button              | Select a unit, or drag a box over many; Shift adds to them.                               |
| Right button             | Send them, fighting on the way, or let diggers mine a crystal; with Shift they only walk. |
| F, X                     | Dig at the place you click next, and stop.                                                |
| 1, 2                     | Train a digger or a trooper.                                                              |
| WASD, arrows, left stick | Move the view.                                                                            |
| Q, E, wheel              | Turn the view, and zoom.                                                                  |
| H                        | Look at the base.                                                                         |
| Space, M                 | Pause, and mute.                                                                          |
| F5, F9                   | Save, and load.                                                                           |

| Folder   | What it has                                                                        |
| -------- | ---------------------------------------------------------------------------------- |
| `land/`  | The ground, what grows on it, and the way around it.                               |
| `units/` | The units, the orders, the fights, and the waves; it knows nothing about pictures. |
| `view/`  | The camera, the models, the sounds, the selection, and the panels.                 |

`just example-release skirmish battle` lets two bots fight with hundreds of units, while the camera moves on its own.
`battle.blood` has the bots, which split their armies into squads, flank, attack, and fall back, and the cuts of the camera.
`just example-release skirmish battle film 46 skirmish.mp4` saves that battle as a video with its sounds but no music, for which it needs `ffmpeg`.

`game.blood` puts the three worlds together and lists their systems, `table.blood` holds what surrounds a game, and `main.blood` has the window and the threads.

`just example skirmish headless 3600` plays a minute without a window and prints a digest of the world, which is the same on every run.
`just example skirmish picture 240 skirmish.png` plays the orders in `demo.blood` and saves the last frame.
