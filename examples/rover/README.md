# rover

A small whole game: drive a rover and pick up gems until the time is up.
It has what most games need around their rules, so it is the place to copy a menu, saves, or live editing from.
Run it with `just example rover`, or with `just live rover` to edit it while it runs.

| Example | What it shows                                                                                                                |
| ------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `rover` | A level in JSON, a model, sounds, a menu, settings, saves, the inspector, remote control, live editing, a page, and a phone. |

| Key                              | What it does                                                                        |
| -------------------------------- | ----------------------------------------------------------------------------------- |
| WASD, arrows, left stick, finger | Drive.                                                                              |
| Escape                           | Open the menu.                                                                      |
| F5, F9                           | Save the game and load it.                                                          |
| F10                              | Save a picture; the message on the screen says where.                               |
| F12                              | Open the inspector: look into the world, change the level, and save it with Ctrl+S. |

| File           | What it has                                                                           |
| -------------- | ------------------------------------------------------------------------------------- |
| `game.blood`   | The components, the rules, the keys, the systems, and the list that a tick runs.      |
| `screen.blood` | What happens once a frame: sounds, the menu, and the inspector.                       |
| `live.blood`   | `Host`, which keeps what outlives a world, and the entry that live editing replaces.  |
| `main.blood`   | The files, the loop, and the ways to run it.                                          |
| `phone.blood`  | The entry of a phone, where SDL calls the exported `SDL_main`.                        |
| `web.blood`    | The entry of a page, which runs the same loop.                                        |
| `assets/`      | The level, the model, and the sounds, which `bitey.app.Screen.assets("rover")` finds. |

## The level

`assets/levels/start.json` places the ground, the rocks, the lights, the camera, and the rover.
Its `rules` say how long a round takes and how often a gem comes, and its `kit` names the mesh, the material, and the sounds that the code uses while it plays.
So another sound or another gem needs no code: put a file in `assets/` and write its path there.

- `add_gem` in `game.blood` shows how to spawn something during play, and `gather` how to take it away.
- `dress` puts the model of a `Body` under its entity as soon as the model is loaded; a pink cube means that the file is missing.
- A model with clips also needs `bitey.render.dress_model` after a load, which gives the loaded nodes their rig again, and a `bitey.render.Player` that says which clip plays.
- `hear` in `screen.blood` plays a sound for each `Cue` that a tick left.
- `Options` in `live.blood` is what the menu changes; `main.blood` writes it to `settings.json` when it has been quiet for a second.

`bitey.app.beside` in `main.blood` starts two threads that read the files in `assets/` and one that mixes the sound, so a slow disk never holds up a frame.
A page has only one thread, so there the same call lets each frame load for a few milliseconds and mix the sound.

## Live editing and saves

`just live rover` rebuilds the lists after an edit and keeps the world.
When a field of `World` changes, the old code saves the world and the new code loads it; new fields need a default.
When `Host` changes, the game is built and started again with a new world.
A changed file in `assets/` is loaded again while the game runs.

The entities and their transforms live in the engine that `Host` holds; `live.blood` lends them to `World` for each call.
So `keep` calls `save` and `load` from the list, where `frame` and `tick` run, and `bitey.app.Saver` writes and reads the file between frames.
A save has every field of `World`, and names the meshes and materials it uses; a mesh made in code needs a name from `add_named`.
