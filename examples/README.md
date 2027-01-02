# Examples

Each folder is one program, and most have several examples.
`just example FOLDER` lists them, or starts the only one, `just example FOLDER NAME` runs one, and the README in the folder says what each of them shows.
Their pictures, models, and sounds are made in code or are small files of our own, so there is nothing to download, except for `still_life`, whose files `just examples/still-life` fetches, and `joyride`, whose models `just examples/joyride` builds with Blender.

`just example FOLDER NAME picture 60 out.png` draws 60 frames without a window and keeps the last one.
Further words change it: `light` or `contrast` for another theme, `x2` for a sharp screen, `beside` to submit on another thread than the game, as a window does, and `script="30 tap Space;40 move 640 360;41 click Left"` for input at the given frames.

`just web-examples` builds them for a browser, and `just web-serve` serves the page that runs them.

## Start here

| Folder     | What it shows                                                     |
| ---------- | ----------------------------------------------------------------- |
| `hello`    | The smallest program that uses the engine.                        |
| `starters` | The three programs to start from: 2D, 3D, and an interface.       |
| `falling`  | The smallest world: three balls and one system, without a window. |
| `cube`     | The smallest program with a window: one cube.                     |
| `ecs`      | Worlds, systems, lists, events, hierarchies, and queries.         |
| `app`      | Game loops, plugins, and settings of the program.                 |
| `usage`    | Common parts of a game, small enough to copy.                     |

## Whole games and scenes

| Folder       | What it shows                                                       |
| ------------ | ------------------------------------------------------------------- |
| `rover`      | A small game with a menu, saves, live editing, a page, and a phone. |
| `skirmish`   | A small strategy game.                                              |
| `showcase`   | Small games, a menu, a loading screen, and a snail for the desktop. |
| `windmill`   | A windmill that shows many parts of the engine at once.             |
| `quads`      | Many moving sprites in one short file.                              |
| `still_life` | An old camera on a table that looks like a photograph.              |
| `joyride`    | A rally car that drives through crates in a freight yard.           |

## Pictures

| Folder              | What it shows                                                 |
| ------------------- | ------------------------------------------------------------- |
| `flat2d`            | Sprites, shapes, tile maps, and text in 2D.                   |
| `solid3d`           | Meshes, lights, shadows, skies, and cameras in 3D.            |
| `solid3d_materials` | Surfaces: glass, metal, transparency, decals, and wireframes. |
| `solid3d_effects`   | Fog, bloom, blur, exposure, and other effects on the picture. |
| `rays`              | Light, bounces, and mirrors from traced rays.                 |
| `shaders`           | Shaders, passes, and compute steps of the game's own.         |
| `camera`            | Ways to move, turn, and shape the view.                       |
| `animation`         | Skeletons, clips, blending, events, and easing.               |
| `gltf`              | Models from glTF files.                                       |
| `gizmos`            | Lines, text, grids, and handles for looking at a scene.       |
| `math`              | Curves, random points, bounds, and shapes.                    |
| `transforms`        | Moving, turning, scaling, and aligning things.                |

## Interface and input

| Folder       | What it shows                                            |
| ------------ | -------------------------------------------------------- |
| `ui_layout`  | Rows, grids, scrolling, clipping, gradients, and layers. |
| `ui_text`    | Text, fonts, and text fields.                            |
| `ui_widgets` | Buttons, sliders, tabs, trees, and docks.                |
| `input`      | Keyboard, mouse, gamepads, and touch.                    |
| `picking`    | What is under the pointer.                               |
| `window`     | Windows, monitors, cursors, and screenshots.             |

## Behind the game

| Folder        | What it shows                                               |
| ------------- | ----------------------------------------------------------- |
| `asset`       | Loading, making, changing, and saving assets.               |
| `audio`       | Sounds, buses, and positions.                               |
| `prefabs`     | Scenes and prefabs in JSON.                                 |
| `state`       | Menus, pauses, and other states.                            |
| `time`        | Clocks, timers, and ticks.                                  |
| `physics`     | Bodies, joints, characters, cars, ragdolls, and queries.    |
| `movement`    | Smooth movement between ticks.                              |
| `async_tasks` | Work on other threads.                                      |
| `mobile`      | A phone: touch, safe areas, the screen keyboard, and sleep. |
| `bare`        | A world without an operating system.                        |
| `reflection`  | Reading and writing data by its fields.                     |

## Tools

| Folder        | What it shows                                      |
| ------------- | -------------------------------------------------- |
| `overlays`    | Overlays that a game shows while it is being made. |
| `diagnostics` | Numbers about the running game.                    |
| `inspector`   | Looking into a world and changing it.              |
| `remote`      | Steering a game from another program.              |
| `save_models` | Writes the models of `models` as glTF files.       |
| `viewers`     | Viewers for models and gamepads.                   |
| `stress`      | Very many of one thing.                            |

## Tests

These are in the folder `tests` beside this one, and they run like examples.

| Folder     | What it shows                                               |
| ---------- | ----------------------------------------------------------- |
| `testbed`  | Many small scenes to look at after a change.                |
| `variants` | Every surface and light with every camera, to test shaders. |

## Used by the others

| Folder        | What it shows                                                |
| ------------- | ------------------------------------------------------------ |
| `show`        | The frame that the small examples run in.                    |
| `models`      | Models made in code.                                         |
| `small_world` | A world that `remote` and `inspector` change through a port. |
