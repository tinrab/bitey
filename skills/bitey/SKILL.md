---
name: bitey
description: Make games, tools, and other interactive programs with the Bitey engine, in Blood. Use when a task touches a project whose `package.blood` names `bitey` or a `bitey.*` package, when code uses `bitey.World`, `bitey.Column`, `bitey.render`, `bitey.ui`, `bitey.content`, `bitey.audio`, `bitey.text`, `bitey.app`, or `bitey.host`, or when someone wants to start a game with Bitey.
---

# Bitey

Bitey is a game engine written in Blood, built around an ECS.
It draws 2D and 3D, and it has a UI, sound, animation, assets, saves, an inspector, and remote control.
It is young: its API changes without notice, so read the source of the version you have instead of relying on memory.

## Before you start

Run `blood --version`.
If Blood is missing, send the user to <https://github.com/anomalyco/blood>, whose README says how to install it; don't install it without asking.
That repository also has a skill for the language in `skills/blood`: load it before you write Blood, because the language is newer than your training.

The project's `workspace.blood` pins the Blood version, and `blood` downloads that version when it is missing.
You also need Clang 16 or newer, LLD, SDL3, and `wgpu-native`; `tools/libraries/fetch` gets the last two, except that Linux takes SDL3 from its distribution and needs `pkg-config` to find it, and [platforms.md](references/platforms.md) has the details for each system.
The commands here are for a shell such as Bash; on Windows, Git Bash runs them.

## Add only the core

A program that needs the ECS, math, time, input, or saves, but no window, can add the core to any Blood project; it needs no other library:

```sh
blood pkg add https://github.com/tinrab/bitey.git --branch=main --name=bitey --path=pkg/bitey --caps=Clock,Env,Fs,Scheduler,Stdio
```

`package.lock` keeps the commit until `blood pkg update`; for a release, write `--tag=NAME` in place of `--branch=main`, and `git ls-remote --tags https://github.com/tinrab/bitey` lists the names.
With fewer `caps`, `blood check` refuses the functions of the core that need the others.
For anything with a window, start as below instead, because the script lists all the packages and what each may use.

## Start a game

```sh
git clone https://github.com/tinrab/bitey
cd bitey
eval "$(tools/libraries/fetch)"
tools/game/new ../mygame mygame https://github.com/tinrab/bitey.git
cd ../mygame
git init && git add .
blood pkg lock
blood run mygame.main
```

The `eval` line sets where the libraries and the tools of the engine (`BITEY_TOOLS`) are, so a new shell needs it again: `eval "$(../bitey/tools/libraries/fetch)"` in the folder of the game.

`tools/game/new` wants a folder that doesn't exist yet; when the user's folder already has files, make the game beside it and copy it over without replacing anything.

This makes the smallest whole game from `template/`: a square in 2D that moves with the keys, one line of UI, a test, and remote control.
`game.blood` has the world, the systems, and what is drawn, and `main.blood` has the loop, which you can mostly leave alone.
Everything else is in the clone, so keep it: `examples/` has a few hundred small programs to copy from.

| To add                                                                                           | Copy from                                                                                      |
| ------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------- |
| A camera, a light, and a mesh in 3D                                                              | [cube.blood](examples/cube.blood)                                                              |
| A menu, sounds, a level in JSON, models, saves, settings, the inspector on F12, and live editing | `examples/rover`, a small game with all of them                                                |
| A page in a browser, or a phone                                                                  | `web.blood` and `phone.blood` in `examples/rover`, and [platforms.md](references/platforms.md) |
| Anything else                                                                                    | `examples/README.md`, which says what each folder shows                                        |

After you copy code that names another package of the engine, run `"$BITEY_TOOLS/game/deps" .`, delete `package.lock`, and run `blood pkg lock`.

## The loop of work

1. Edit, then run `blood test` on the files you changed.
   The first test and the first build compile the engine and take some minutes; later ones are faster.
2. Run it without a window: `blood run mygame.main -- headless 600` runs 600 ticks, and `blood run mygame.main -- picture 90 build/picture.png` draws 90 frames and saves the last one.
   Look at that picture after every change that can be seen.
   Read what both print, too: a level or a file that can't be loaded is a line in the log, and the exit status is still 0.
3. At the end, run `blood check`, `blood lint *.blood`, and `blood test`.

`"$BITEY_TOOLS/game/live" mygame` runs the game and takes its systems again after every edit, while the world stays; the game needs a `live.blood` for that, as in `examples/rover`.

To look into a running game, start it with `BITEY_PORT=4747 blood run mygame.main` and send it requests; [game.md](references/game.md) has them.
Never run two `blood` commands at once in one project; they share `.blood/`.

## How a game is built

- **World:** a struct with `@derive(bitey.World)`.
  Its fields are columns (one per component), resources (any other value), events, and the worlds of plugins.
  Nothing is registered, but every component needs `Default`, and `std.Json` too when the world has `@derive(bitey.Saved)`.
- **Entity:** a row number, a `u64`, from `entities.spawn_in(group)`.
  Keep a `bitey.Entity` from `entities.at(row)` when you store it, because row numbers are used again.
- **System:** a function.
  `@derive(bitey.Each)` turns a function over one row into a loop, on one thread or on many; `@derive(bitey.System)` is for functions over whole columns.
- **List:** a service with `@derive(bitey.Systems)`; its order is the order of the systems.
- **Loop:** the game owns it, and `bitey.app` has its parts: a window, a page, a picture, or nothing to draw on.
  Ticks have a fixed length, frames any length, and the engine draws between two ticks.

```blood
@derive(Copy, Default) pub struct Spin { pub speed: f32 = 1.0 }

@derive(bitey.World, Default) pub struct World {
    pub engine: bitey.engine.World
    pub scene: bitey.render.World
    pub spins: bitey.Column<Spin>
}

@derive(bitey.Each)
pub fn spin(mut at: bitey.Transform, spin: Spin, @bitey.Each(is: .Shared) time: bitey.Time) {
    at.rotation = bitey.Quat.from_rotation_y(spin.speed * time.delta).mul(at.rotation).normalized()
}

@derive(bitey.Systems)
pub service Tick {
    fn world(mut w: World)
    @bitey.add(call: spin.each) fn spin(p: spin.Inputs)
    @bitey.include(run: bitey.transform.Systems.run, plan: bitey.transform.Systems.plan, lent: bitey.transform.Systems.lent)
    fn transforms(mut engine: bitey.engine.World)
    @bitey.reaps fn reap(mut w: World)
}

pub fn tick(mut w: World) { Tick.step(mut w) }
```

`Tick.step(mut w)` runs the list once.
The list of a tick ends with `@bitey.reaps`: despawned entities stay until then, and old events go.

## Rules that save time

- Blood has no imports: write every name in full, such as `bitey.render.Camera`.
- `column.get(i)` gives an `Option` to read, and `column.edit(i) { mut it => it.x = 1.0 }` writes the row when it is there.
  Writing to a copy of a value changes nothing.
  When the change must return, fail, or call a service, `let row = column.on(i)` gives a slice with zero or one row, and `row[0].x = 1.0` writes it.
- Put what a tick decides into the world, and keep assets, the renderer, the mixer, and the UI outside it: the world is what gets saved, copied, and compared.
- Spawn with a group number for each kind of entity, so that one kind shares pages and its loops are fast.
- `bitey.engine.World` has the time, the input, the window, random numbers, transforms, and the parent of each entity; `bitey.render.World` has cameras, lights, meshes, sprites, and text.
  Add your columns beside them.
- Units are meters, seconds, and radians; Y is up, and cameras look along negative Z.
- Every package of the engine that you use needs its own `Dep` in `package.blood`, with the `caps` that it needs; `"$BITEY_TOOLS/game/deps" .` writes them.
  Then delete `package.lock` and run `blood pkg lock`.

## Find things

| Question                          | Where                                                                                            |
| --------------------------------- | ------------------------------------------------------------------------------------------------ |
| Which functions does a type have? | `blood map --sig 'bitey.Column.*'`                                                               |
| Which fields does a type have?    | `blood show bitey.render.Camera`                                                                 |
| How is it used?                   | `examples/README.md` in the repository of the engine, then `blood run FOLDER.main -- NAME` there |
| Why was it refused?               | The message itself; most name the fix                                                            |

## When the engine is wrong or lacks something

You may find a bug in Bitey, a missing feature, or a mistake in this skill while you work on something else.
Don't only work around it: the engine is young, and a report helps everybody.

1. Make sure that it is the engine: repeat it in a few lines, or with a program from `examples/`, and look for the answer in [traps.md](references/traps.md) and in the source.
   What Blood itself gets wrong belongs to <https://github.com/anomalyco/blood>.
2. Look for the same report in <https://github.com/tinrab/bitey/issues>, open and closed: `gh issue list -R tinrab/bitey --state all --search "WORDS"`.
3. Write a draft with a title that names the problem.
    - **For a bug:** the smallest code that shows it, what you expected, what happened with the whole message, the commit of Bitey from `package.lock`, `blood --version`, the system, and the GPU when it is about drawing.
    - **For a feature:** what you wanted to make, what you tried, and the call you wish for.
4. Show the user the draft and ask whether to open it, unless they already said that you may open issues.
   An issue is public and carries their name: leave out keys, paths of their computer, and code or names of their project.
5. Open it with `gh issue create -R tinrab/bitey --title "TITLE" --body-file FILE`.
   Without `gh`, or when it fails, give the user the draft and <https://github.com/tinrab/bitey/issues/new>.

Then go on with the task, and tell the user which workaround you used and where it is.

## Read next

| Task                                                                 | Read                                                                              |
| -------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| Components, systems, events, threads, hierarchies, observers         | [ecs.md](references/ecs.md) and [ecs_guide.blood](examples/ecs_guide.blood)       |
| The app, the loop, time, input, states, tests, saves, remote control | [game.md](references/game.md)                                                     |
| The smallest program with a window                                   | [cube.blood](examples/cube.blood) and [its manifest](examples/cube_package.blood) |
| Cameras, lights, materials, sprites, animation, shaders              | [drawing.md](references/drawing.md)                                               |
| Bodies, collisions, joints, characters, ray casts                    | [physics.md](references/physics.md)                                               |
| Menus, HUDs, text, themes                                            | [ui.md](references/ui.md)                                                         |
| Files, models, scenes, sound                                         | [content.md](references/content.md)                                               |
| Browsers, phones, shipping, GPUs, libraries                          | [platforms.md](references/platforms.md)                                           |
| Something compiles and is wrong, or is refused for no clear reason   | [traps.md](references/traps.md)                                                   |
