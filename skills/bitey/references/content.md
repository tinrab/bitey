# Files, models, scenes, and sound

`bitey.content.World` holds the assets, outside the game's world.
Asking for a file gives a handle at once, and the file arrives later:

```blood
let hero = assets.load_model("models/hero.glb")
let wood = assets.load_image("wood.png")
if assets.images.ready(wood) { }
if assets.images.get(wood) is .Some(image) { width = image.width }
```

- Paths are relative to `assets.root`; `bitey.app.Screen.assets("mygame")` finds the folder in a checkout and in a shipped game.
- Something must load: threads with `bitey.app.beside` or `bitey.content.load_beside`, a few milliseconds each frame with `assets.load_some(4.0)`, or everything at once with `assets.load_now()`, which suits tests and pictures.
  `bitey.app` does this for you, and a loop of your own calls `assets.report(mut engine.logs)` after it; otherwise nobody sees what went wrong.
  A format of the game goes to the calls that end in `_with`, such as `assets.load_now_with(mut formats)`.
- Options follow the path: `assets.load_image("map.png", linear: true, mips: false)`; `assets.defaults` holds what all others get.
- A handle is a plain value that keeps nothing alive.
  Load between `assets.begin_group()` and `end_group()`, and let everything go with `release_group(group)`.
  `assets.in_group(group) { mut a => a.load_image("wall.png") }` adds to a group later, and the group `.Counted` frees what nothing uses.
- `assets.meshes.add(mesh)` and `materials.add(material)` take what you make in code.
  Add it once and keep the handle; adding every frame fills memory.
- `assets.materials.edit(handle) { mut m => m.roughness = 0.2 }` changes an asset, and everything that uses it follows.
- A failed image gives a placeholder; `assets.images.error(handle)` says why.

It reads glTF, PNG, JPEG, HDR, EXR, KTX2, DDS, TIFF, and SVG, and WAV, FLAC, Ogg Vorbis, MP3, and AAC.

## Models

```blood
if assets.models.ready(hero) {
    let play = bitey.render.SpawnOptions { play: .Named { name: "walk" } }
    if bitey.render.spawn_model(mut w.engine, mut w.scene, assets, hero, bitey.Transform {}, play) is .Some(root) {
        w.engine.children.attach(root, i)
    }
}
```

Spawn it once the model is ready, as a child of the entity that the game moves.

## Scenes

A scene is JSON with materials, resources, and entities whose components are named by the fields of the world:

```json
{
    "format": "bitey.scene",
    "version": 1,
    "materials": { "gold": { "metallic": 1.0, "roughness": 0.2 } },
    "entities": {
        "ball": {
            "components": {
                "engine.transforms": { "translation": { "y": 1.0 } },
                "scene.meshes": {
                    "mesh": { "@mesh": "shape:ico_sphere 0.5 2" },
                    "material": { "@material": "gold" }
                }
            }
        }
    }
}
```

`bitey.content.decode_scene(text, path, bitey.content.Prefabs.new())` reads it, and `bitey.content.spawn_scene(mut w, scene, mut assets)` asks for its files and puts it into the world; `start` in `examples/rover/game.blood` shows both.
`format`, `version`, and `entities` must be there, so a file with only `resources`, such as the rules of a game, still needs `"entities": {}`.
A scene may use others as prefabs, from the `bitey.content.Prefabs` that `decode_scene` takes.
`scene.load_links(mut assets)` asks for the files earlier, and `spawn_scene_bare` spawns into a world without assets.
Log `scene.problems` and the `problems` of what `spawn_scene` returns, because a misspelled name is a problem there and not an error.
The inspector writes such files.

## Sound

```blood
let _ = mixer.play(bitey.audio.Play { sound: w.kit.hit, volume: 0.8, at: .Some(position), far: 40.0 })
mixer.set_bus_volume(bitey.audio.Bus.MASTER, 0.5, 0.2)
```

Sounds with `at` are heard from the place given to `mixer.set_listener`.
Buses have volume, filters, echo, reverb, and ducking.
Let a tick push an event into `bitey.FrameEvents` and play it in the frame, so that the rules run without sound.
