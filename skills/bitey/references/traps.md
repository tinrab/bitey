# Traps

Blood's own skill lists the traps of the language; these come up most in games.

## Compiles, and is wrong

- `let p = v[i]` copies a `Copy` struct, and `if x is .Some(p)` gives something to read.
  Writing to either changes nothing in the world; write through `column.edit(i) { mut it => .. }` or `v[i].x = 1`.
- Never pass a value and `mut` of the same value in one call or one compound assignment.
- Subtracting unsigned numbers below zero, and converting a number that doesn't fit, end the program.
  Add before you subtract, and clamp before you convert.
- A row number that was stored across ticks can belong to another entity.
  Store a `bitey.Entity`.
- A tick whose list has no `@bitey.reaps` never removes anything, and its events pile up.
- `column.news_words` before `reap` reports the same rows again in the next tick.
- A main loop of your own that never calls `assets.report` hides every file that failed to load.
- A level that can't be read is an error in the log, and the game goes on without it.
- `assets.images.get` of a file that failed gives the placeholder; ask `ready` first.
- Assets that are added every frame, or in every tick, are never let go.

## Refused, and the message doesn't say why

- **Two borrows of one owner:** `w.draw(w.player(x))` borrows `w` twice.
  Take the inner value into a local first.
  In the same way, `let row = w.things.on(i)` holds `w.things` until the last use of `row`, so read other fields before it.
- **A view that must be owned:** clone a `str` with `.clone()`, and what comes from `get` with `.to_owned()`.
- **"no impl of the required trait" for a component:** it lacks `Default`, or `std.Json` in a world with `@derive(bitey.Saved)`.
  An enum inside it needs a default as well: `pub side: Side = .Left`.
- **"unsupported generics":** the entry isn't the one in the manifest, or it isn't named `main`.
- **"this call needs ..":** a layer in one flat `provide` can't see its neighbors.
  Nest them: `bitey.app.Native` outside, `bitey.app.Window` inside.
- **`unbound_name` in a file that is right:** another file of the package doesn't parse, or the package has no `Dep` in `package.blood`.
- **Names:** a name exists once in a whole package, even when it is private, and each `World` needs a namespace of its own, because a world is always called `World`.
  `test` and `region` are keywords.
- **Closures** can't be kept in a field or a local; keep a named function, and never in a world.
- **Trailing closures** don't parse in the header of `if`, `for`, or `match`: write `xs.any({ x => x > 0 })`.
- **Struct literals** don't parse bare in an `if` condition; bind them first.
- `check` can pass where `build` refuses, so build before you say that it works.

## Shaders

- `from` and `varying` are reserved words in WGSL.
- Browsers want parentheses where `*` and `^` mix, and `wgpu-native` accepts them left out.
- Take derivatives before you branch on what kind of surface it is.
