# game_name

A game made with Bitey.

You need Blood in `~/.blood/bin`, Clang 16 or newer, LLD, and on Linux `pkg-config` and SDL3 3.4 or newer with its files for development.
A script in a checkout of the engine fetches the other libraries, and prints what the shell must export:

```sh
eval "$(../bitey/tools/libraries/fetch)"
git init
git add .
blood pkg lock
blood run game_name.main
```

| File               | What it has                                                       |
| ------------------ | ----------------------------------------------------------------- |
| `game.blood`       | The components, the keys, the systems, and what is on the screen. |
| `main.blood`       | The loop and the ways to run it.                                  |
| `game_tests.blood` | Tests of the rules, which need no window.                         |
| `package.blood`    | The packages of the engine that the game uses.                    |

`blood run game_name.main -- headless 600` runs 600 frames of one tick each without a window.
`blood run game_name.main -- picture 90 build/picture.png` draws 90 frames without a window and saves the last one.
`BITEY_PORT=4747 blood run game_name.main` lets a program on this computer look into the game and play it; `curl -d '{"do":"help"}' http://127.0.0.1:4747` lists what it can ask.

Put pictures, models, and sounds in a folder `assets`, and load them by their path in it.

`blood pkg update` takes the newest commit of the engine, and `package.lock` pins it.
When code names a package of the engine that isn't in `package.blood`, run `"$BITEY_TOOLS/game/deps" .`, delete `package.lock`, and run `blood pkg lock`.
When the engine comes from a folder of this computer, Blood fetches it only with `BLOOD_PKG_ALLOW_LOCAL=1`.

The examples of the engine show the rest: `examples/rover` is a small whole game with a menu, sounds, saves, live editing, a page, and a phone.
