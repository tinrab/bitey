Bitey is a data-driven game engine written in Blood, built around its ECS.

This is a greenfield project with no users to keep compatible with.
Never worry about backwards compatibility of any kind; this matters more than almost any other rule here.
There are no deprecated aliases or shims and no legacy code paths.
When an API changes, update every use in the same change and delete the old form.

Explore the relevant code and the closest existing implementation before changing or adding anything.
Private notes for this checkout are in `wip/AGENTS.md` when it exists; read it before larger work.

## Design

The goals of the engine, in order: speed, versatility, extensibility.
Short code comes last, because most Blood is written by AI.

- The design is settled but not final: when the work shows that a part is wrong, change the design in the same change as the code, and say so.
- Build only what the current plan lists.
- When a task conflicts with the design, or the design with itself, say so and say which way you went.
- Try a risky idea in a small program before building on it, and measure it against the simplest version.

### ECS

- A world is a struct named `World` with a derive; its fields are columns, resources, and the worlds of plugins.
- A column stores a component in pages of 1,024 rows, indexed by entity slot.
  Entities are spawned into groups, so that one kind shares pages.
- Hot loops are functions over one row; a derive writes the loops, on one thread and on many.
  Everything else is a function over whole columns.
- Systems run in the order of their list, and lists nest; threads split the work inside a system.
- Inserting, removing, and spawning happen at once; despawning waits for a visible step at the end of the tick.
- Observers, hooks, recorded commands, and components made at run time exist for what the static world can't express; hot code uses columns.
- There are no archetypes and no registration.

### Engine

- The game owns the main loop.
- Assets, renderer state, and channels stay outside the world, because the world is what gets cloned, digested, and saved.
- Handles are plain values that own nothing; assets are released in groups.
- The renderer reads arrays that extraction fills, and passes append commands as data that the host replays.
- The UI is our own and is rebuilt every frame.

## Workspace

Blood has no imports, so every use spells out the full name, and short names decide the packages.
The core is one package, `bitey` in `pkg/bitey`, so games write `bitey.Column` and `bitey.Vec3`.
Child packages exist only at real boundaries.
They sit in layers, and a package or folder depends only on its own layer or the ones before it.

| Layer      | Package                                                                                                                 | Holds                                                                                                                                        |
| ---------- | ----------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| Foundation | `bitey`                                                                                                                 | Math, colors, shapes                                                                                                                         |
| World      | `bitey`                                                                                                                 | Columns, entities, systems, lists, events, transforms                                                                                        |
| Runtime    | `bitey`, `bitey.server`, `bitey.remote`                                                                                 | Time, input, handles, logging, clean stops, remote control's messages                                                                        |
| Content    | `bitey.content`, `bitey.shader`, `bitey.gpu`, `bitey.text`, `bitey.audio`, `bitey.import`, `bitey.fetch`, `bitey.video` | Assets, images, meshes, scenes, animation, shader code, GPU commands, fonts and text, the mixer, packing, assets over the network, recording |
| Simulation | `bitey.physics`                                                                                                         | Bodies, colliders, joints, characters, and queries, over the solver bbox3d                                                                   |
| Host       | `bitey.host`                                                                                                            | SDL3 for windows, input, gamepads, and sound output, and `wgpu-native` for the GPU                                                           |
| Browser    | `bitey.web`                                                                                                             | The same services as `bitey.host`, over WebGPU and the browser's own interfaces                                                              |
| Rendering  | `bitey.render`, `bitey.ui`                                                                                              | Extraction, passes, 2D, 3D, HUD, and tools' widgets                                                                                          |
| Tools      | `bitey.tools`                                                                                                           | Inspector, remote control, and screenshots                                                                                                   |
| App        | `bitey.app`                                                                                                             | Ways to run a game: in a window, on a page, as a picture, and without any; its frame, and its threads                                        |
| Programs   | `examples/`                                                                                                             | Examples                                                                                                                                     |

- Create a package when its first code arrives.
- Everything before the Host layer runs without a window or a GPU, so tests can run it headless.
- Nothing uses `std.Unsafe`, because Blood refuses it in a package that a game fetches through Git.
- Only `bitey.host` and `bitey.web` touch the outside: the first through C bindings, the second through its own small JavaScript.
  Nothing outside them sees a raw handle or address, and there is no C code.
- The names of the host's C callbacks are public interface, since every game lists them in its manifest.
- A system list holds at most 500 systems; nest lists by plugin.
- When a change would need a dependency on a later layer, move the item to an earlier one or use a service.
- The Blood version lives only in `workspace.blood`.

## Blood

- Before writing a helper, check `std` and Blood's own packages; `math`, `image`, `color`, `audio`, and `shader` cover part of what an engine needs.
- Load the `blood` skill before writing Blood, when it is available.
- Blood changes with every release and is newer than your training, so check the pinned version's source, `blood guide`, or `blood map --sig` instead of relying on memory.
- `blood guide style` and `blood guide naming` are the source of truth for style.
- Read what a refusal says before working around it; most name the fix.
- Some mistakes compile and give wrong results:
    - Never pass a value and `mut` of the same value in one call or one compound assignment.
    - Never write through `let p = v[i]` or a pattern binding; the write is lost.
- Upgrade Blood only when asked.

## Style

One way for each thing, in every package:

- **Letting go:** `remove` takes something out of a collection, `clear` empties it, `drop` gives back what `add` made, `release` gives back GPU or system things, `stop` ends something that runs, and `finish` ends a builder.
- **Making:** `new` only where something has to be made, `X {}` or `default()` for plain values, `from_*` for conversions, and `with_*` for a copy with one change.
- **Asking:** `get` returns an `Option` of a view, `find` searches by name, and `is_*` and `has_*` answer yes or no.
- **Missing values** are an `Option` in every public field and result, never `0` or the largest number; packed forms stay inside hot structs.
- **Results:** return something only when callers use it.
- **Choices:** take an enum instead of a `bool` whose meaning the call hides.
- **Options:** one function with a defaulted `Options` struct as its last argument before a block, not a second function; `Settings` are what a player keeps.
- **Errors:** an enum named `Error` or `Owner.Error` with a lowercase `message()`.
- **Constants** are in capitals, also on types: `Vec3.ZERO`, `Key.ESCAPE`.
- **Ids** have a type of their own, not a bare number.
- **Methods:** a function with a clear subject is a method; a prefix such as `gltf_` is only for private helpers.
- **Parameters:** `seconds` is a span of time, `at` a place, `center` a middle, and `mut out` comes last.
- **Layout:** one statement on a line, one field on a line from the fifth field on, and at most 140 characters.
- `priv` is the default; `pub` is for what a game may call.
- One way to do a thing: a new form replaces the old one everywhere in the same change.

## Working order

- While editing, run `blood test` on the files you change; it checks what the tests reach.
- Write the changes a step needs first, then run the most specific check for them.
- At the end of a task, run `format`, then `just verify` once.
- Never run several `blood` commands at once in this checkout; they share `.blood/`.

## Environment and commands

SDL3, `wgpu-native`, Vulkan, Clang, and LLD come from `flake.nix` through direnv, and Blood from `~/.blood`.
Outside a direnv shell, run commands through `nix develop -c`, such as `nix develop -c just verify`.
`just doctor` shows the tools and GPUs the shell sees.
Use `uv` for Python.
`just software <command>` runs a command on the software GPU driver that the flake pins, which picture tests use.
Nix only sees files that Git tracks, so `git add` a new file that `flake.nix` uses.

## Tests

- Tests cover the behavior of the engine, and run without a window or a GPU unless they test the Host or Rendering layer.
- Keep them few: add one only when nothing else would catch the bug, and delete tests that no longer earn their run time.
- Pictures are compared on the software driver, never on a real GPU.
- Nothing in a test times anything, and there are no benchmarks unless asked for.

## Generated files

Never edit generated files by hand, such as bindings, shader constants, reference pictures, and lock files; change the generator or its input, and regenerate.

## This repo will be public

Write everything that is committed for strangers, and assume that a pushed commit can't be taken back.
Before every commit, stage the changes and run `just leaks`; it searches them for secrets and local paths.
It finds only what has a known shape, so read `git diff --cached` as well.

Keep out of commits, commit messages, and file names:

- Secrets: keys, tokens, passwords, and `.env` files.
  If one was ever committed, say so at once: it must be replaced, and deleting the line isn't enough.
- Anything about a person or a machine: names, e-mail addresses, private quotes, home folders, host names, hardware identifiers, and session IDs.
- Other private projects, and what is in them.
- Notes, plans, logs, and benchmark results; these go in `wip/`.
- Copies of third-party source, and assets without a license that allows sharing them.

Code, shaders, or tests adapted from another project keep the notice their license asks for, in the same change.
Look at a picture, a recording, or a data file before adding it, and strip its metadata.
Commit and push only when asked, and never publish, open an issue, or post anywhere else on your own.

## Constraints

- Use typed errors with lowercase messages.
- Fix what `just lint` reports instead of suppressing it.
- Write no code comments: no doc comments (`///`) and no `//` comments.
- Write each sentence of prose on its own line.
- Don't edit this file unless asked.
- Temporary files, notes, logs, and todo lists go in `wip/`, which is gitignored.
- A commit message is a single line.
