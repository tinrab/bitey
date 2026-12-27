# Joyride

Drive a rally car through crates, barrels, and cones in a freight yard, in the evening or at night.

The models aren't in the repository.
Build them once with [Blender](https://www.blender.org), which takes about 15 minutes, then play:

```sh
just examples/joyride
just example-release joyride
```

| Key                   | What it does         |
| --------------------- | -------------------- |
| WASD, arrows, gamepad | Drive                |
| Space                 | Handbrake            |
| R                     | Put everything back  |
| F                     | Turn the car upright |
| N                     | Evening or night     |
| T                     | Slow motion          |
| H                     | Hide the panel       |
| F11                   | Fullscreen           |
| Mouse                 | Look around and zoom |

The scripts that make the models and their textures are in `art/`.
`just examples/joyride crate` builds only the crate again.
