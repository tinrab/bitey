# bare

| Example       | What it shows                                                                                     |
| ------------- | ------------------------------------------------------------------------------------------------- |
| `bare_garden` | A world with columns, ticks, spawning, and despawning in a module that asks its host for nothing. |

The core package needs no operating system: this builds for WebAssembly without a single import, and any machine that runs the module runs the world.

```sh
tools/web/program bare build/bare.wasm
```

On a desktop the same world prints its digest, which is the number that `bare_garden(600)` returns.
