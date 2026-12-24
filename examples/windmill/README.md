# Windmill

A windmill on a hill, with a day that passes.
Run it with `just example windmill`.

| Example    | What it shows                                                                                                                                                                          |
| ---------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `windmill` | Meshes and a model made in code, a clip that turns the sails, a sky with a moving sun, shadows, glass, particles, sounds made in code, and a panel that changes the hour and the wind. |

| Key                       | What it does         |
| ------------------------- | -------------------- |
| WASD, arrows, right stick | Turn the camera.     |
| Wheel                     | Move closer or away. |
| Space                     | Pause.               |
| C                         | Ring the chime.      |
| Escape                    | Close the window.    |

| File                         | What it has                                                   |
| ---------------------------- | ------------------------------------------------------------- |
| `world.blood`                | The components, the systems, the keys, and what stands where. |
| `shapes.blood`, `mill.blood` | The meshes and the model of the mill.                         |
| `sounds.blood`               | The chime and the wind.                                       |
| `stage.blood`                | What happens once a frame, and the panel.                     |
| `main.blood`                 | The window, the threads, and the modes.                       |

`just example windmill headless 600` runs 600 frames without a window, and `just example windmill picture 90 windmill.png` saves the last of 90.
A test compares such a picture with `examples/windmill/windmill.png`.
