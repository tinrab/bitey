# Diagnostics

Numbers about the game while it runs.

Run one with `just example diagnostics NAME`; without a name, the program lists them.
`overlays diagnostics_overlay` shows such numbers on the screen.

| Example                         | What it shows                                                                                                      |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `custom_diagnostic`             | Counts of a race and the measured time of its ranking, with their average, range, and percentiles.                 |
| `enabling_disabling_diagnostic` | One costly number is switched off and on while the others go on, and nothing is computed for it meanwhile.         |
| `frame_pacing`                  | Three runs with the same average frame time, told apart by how even their frames are.                              |
| `tracy_viewer`                  | Times of nested work, memory, numbers, and log lines go live to the Tracy profiler on this computer.               |
| `log_diagnostics`               | Frame time, frames per second, and entities go to the log and to a file once a second, and later only one of them. |
| `trace`                         | What every frame spent its time on, as a file that trace viewers open.                                             |
