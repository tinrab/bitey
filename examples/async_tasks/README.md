# Async tasks

Work beside the main loop.
There is no async runtime: a task is a function that runs on another thread, and a `scope` ends when all of its tasks have.

Run one with `just example async_tasks NAME`; without a name, the program lists them.

| Example                           | What it shows                                                                                         |
| --------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `async_channel_pattern`           | A dozen tasks send what they made through a channel, and the game spawns a cube for each.             |
| `async_compute`                   | A system asks for islands as a boat nears them, and they enter in the order asked while frames go on. |
| `background_jobs`                 | A system asks for work that spans ticks, and the answers enter in order, each in its tick.            |
| `external_source_external_thread` | A thread that never ends feeds the events of the world until the game closes the channel.             |
