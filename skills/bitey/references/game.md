# The game around the world

## The loop

[cube.blood](../examples/cube.blood) is the smallest loop with a window:

1. `app.open(mut engine)` opens the window and gives the renderer.
   `bitey.app.App` holds what every game has beside its world: `assets`, `ui`, `overlay`, `mixer`, and `run`, which counts the frames.
2. `app.receive(mut engine)` hands the events to the UI first and to the game second, and loads files; it is false once the window was closed.
3. `while bitey.begin_tick(mut engine) { tick(mut w) }` runs as many ticks of fixed length as the time asks for.
4. Work of the frame follows: cameras, the UI, sound, and `bitey.render.animate`.
5. `app.draw(mut renderer, mut engine, scene)` draws, plays the sound, and logs what went wrong.

```blood
let app = bitey.app.App.new("mygame", asked)
let w = open(mut app.assets)
let r = app.open(mut w.engine) catch { e => {
    std.sys.Stdio.eprintln(e.message())
    return 1
} }
bitey.app.beside() {
    while app.receive(mut w.engine) {
        while bitey.begin_tick(mut w.engine) { tick(mut w) }
        frame(mut w, mut app)
        app.draw(mut r, mut w.engine, w.scene)
    }
}
app.close()
```

`bitey.app.beside() { }` around the loop starts the threads that load files and mix sound.

The same loop runs in four ways, and `bitey.app.Asked.read(0)` reads which one the player asked for:

| Layers               | Way                                                                           |
| -------------------- | ----------------------------------------------------------------------------- |
| `bitey.app.Window`   | A window, inside a `provide` of `bitey.app.Native`.                           |
| `bitey.app.Page`     | A page in a browser, inside a `provide` of `bitey.web.Js`.                    |
| `bitey.app.Picture`  | Some frames without a window, inside `Native`, and a picture of the last one. |
| `bitey.app.Headless` | Some frames without a window or a GPU, for tests and servers.                 |

`needs { bitey.app.Kit }` names all services that such a loop uses.
`app.close()` gives the exit status, which is 1 when the GPU or the renderer reported a problem, and saves the picture.
`app.run.is_stepped()` is true for a picture and without a window, where every frame lasts one tick.

A loop without `App` can use `bitey.app.Run`, which has the same steps one by one, or do it all:
`bitey.begin_frame(mut engine)` reads the clock and the events, and `bitey.content.load_beside(2) { crew => .. }` around the loop starts two loaders.
Then call these once a frame, or nobody hears what went wrong while loading:

```blood
assets.deliver(crew, .Free)
assets.report(mut engine.logs)
engine.logs.flush()
```

The template has this loop with `bitey.app.Tools` around it, which adds remote control.
`examples/rover` does more: it keeps settings and saves, opens the inspector, and swaps its code while it runs.
There, `game.blood` has the rules, `live.blood` has `Host`, which keeps what outlives a world, `screen.blood` has the work of a frame, and `main.blood` has the loop.

## Time

`engine.time.delta` is the length of a tick in seconds, and `real_delta` the length of the frame.
`time.scale` slows the game down, and `time.paused` stops the ticks while frames go on.
Moving things in ticks looks smooth, because the renderer draws between the last two transforms; use `engine.teleport(i, to)` for a jump that must not be smoothed.

## Input

Bind actions instead of asking for keys:

```blood
@derive(Copy, std.Eq, std.Json, std.Show) pub enum Action { Move, Jump }
pub struct Keys { pub map: bitey.Actions<Action> }

let map: bitey.Actions<Action> = bitey.Actions {}
map.bind(.Move, .keys(bitey.Key.W, bitey.Key.A, bitey.Key.S, bitey.Key.D))
map.bind(.Move, .left_stick())
map.bind(.Jump, .key(bitey.Key.SPACE))
map.bind(.Jump, .pad(bitey.PadButton.START))

let way = map.vector(w.engine.input, .Move)
if map.pressed(w.engine.input, .Jump) { }
```

`input.pressed(key)`, `held`, and `released` ask directly.
`pressed` is true in one tick for each press, and never lost between ticks.
`input.fresh` holds what lasts one frame, such as `pointer_by`, `wheel`, and `gesture`.

For several players, give each a map of their own, and `map.seat = bitey.PlayerSeat.pad(1)` makes it hear only the second gamepad; see `examples/input/two_players.blood`.

`input.touches` has ten places, so skip those that aren't `down`.
`touch.start` and `touch.at` are in the units of `engine.window.size`, with Y down, and `touch.moved()` is the way between them:

```blood
for touch in input.touches {
    if !touch.down { continue }
    let right_half = touch.start.x > window.size.x.to_f32() * 0.5
}
```

`input.touch_center` is the middle of the fingers, not of the screen.

`engine.window` holds what the game wishes, and `engine.window.now` what the host reports, such as `pixels`, `scale`, and `focused`.

## States

`bitey.State<Screen>` holds `now`; `state.set(.Playing)` asks for a change, and `state.turn_with(only_in, mut entities)` makes it and despawns what belonged to the old state.
`state.frame.entered(.Playing)` and `left` say what changed this frame, `state.tick` says it for ticks, `bitey.OnlyIn` ties entities to a state, and `examples/state` shows menus, pauses, and states inside states.

## Tests

Ticks need no window, so test the rules:

```blood
test "a round ends" {
    let w = World.default()
    for _ in 0..600 {
        bitey.step_frame(mut w.engine, 1.0 / 60.0, [bitey.Event.key_down(bitey.Key.D)])
        while bitey.begin_tick(mut w.engine) { tick(mut w) }
    }
    assert w.round.over
}
```

`bitey.save_unchecked(w)` and `bitey.digest(w)` compare whole worlds; the world needs `@derive(bitey.Saved)`.
Take random numbers from `engine.random` and the same input gives the same world.

## Saves and settings

`@derive(bitey.Saved)` on the world, `std.Json` on the components, and `@bitey.Saved(skip: true)` on what must not be saved are enough:

```blood
let file = bitey.content.SaveFile.new("mygame", 1, "level 3")
let _ = file.save_world("world", w, assets)?
let saves = bitey.content.Saves { folder, game: "mygame" }
saves.write("quick", file)?
```

`saves.read("quick")` gives the file back, and `file.load_world("world", mut w, mut assets)` puts it into the world.
Both `save_world` and `load_world` return a list of what they had to leave out.
`bitey.app.Saver` does the steps between frames for a game: `ask_save`, `ask_load`, and `settle`.
`saves.list()` gives the newest first, `write_rolling` keeps the last few, and `version` and `steps` in `Saves` upgrade older files.
New fields need a default, so that old saves still load.
Name meshes and materials that are made in code with `add_named`, because a save refers to assets by name.
`bitey.Settings.open<T>(path)` opens a file of settings and `settle` writes it after a change, and `bitey.app.Screen.folders("mygame")` gives the folders of the player.

## Looking into a running game

F12 opens the inspector in `examples/rover`; `press` and `frame` in its `screen.blood` show what a game needs for that.

With `BITEY_PORT=4747` set, a game answers one line of JSON for each request, on this computer only:

```sh
echo '{"id":1,"do":"state"}' | nc 127.0.0.1 4747
curl -d '{"do":"entities","with":"players"}' http://127.0.0.1:4747
```

`help` lists every request.
Only the way with a window answers, not `headless` or `picture`.
On Linux without a screen, or to leave the user's screen and speakers alone, start it with `SDL_VIDEO_DRIVER=dummy SDL_AUDIO_DRIVER=dummy BITEY_PORT=4747 blood run mygame.main`.
There are requests to list and change entities, read and write components, press keys, click, pause, step, and take a screenshot, so an agent can play the game and see it.
The answer to `screenshot` says where the file is, which is in the player's folder of pictures; delete it when you are done.
