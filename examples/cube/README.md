# cube

The smallest program with a window: a camera, a light, a cube that turns, and the loop.
Run it with `just example cube`, draw a picture with `just example cube picture 60 cube.png`, and run it without a window or a GPU with `just example cube headless`.

| Example | What it shows             |
| ------- | ------------------------- |
| `cube`  | One window with one cube. |

`engine` holds what every world has, such as entities, transforms, time, and input; `scene` holds what is drawn, and `assets` what it is made of.
`bitey.app.App` opens the window and holds `assets`, the UI, and the mixer.
`app.receive` reads the clock and the events, `begin_tick` runs once for each 60th of a second that passed, and `app.draw` shows the result.

`examples/ecs` goes on with worlds and systems of your own, and `just new FOLDER NAME ADDRESS` starts a whole small game with sound, input, and a menu.
