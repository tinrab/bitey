# Drawing

An entity with a `bitey.Transform` in `engine.transforms` and one of these in `bitey.render.World` is drawn:

| Column                                           | Holds                                                                               |
| ------------------------------------------------ | ----------------------------------------------------------------------------------- |
| `cameras`                                        | `Camera`: projection, order, layers, clear color, tone mapping, focus, reflections. |
| `lights`                                         | `Light`: `.Directional`, `.Point`, or `.Spot`; `shape` makes it a lit area.         |
| `meshes`                                         | `MeshInstance { mesh, material }`.                                                  |
| `sprites`                                        | `Sprite { image, size, uv, color, order }`.                                         |
| `texts`                                          | Text in the world.                                                                  |
| `tile_maps`, `emitters`, `decals`, `flat_lights` | Tile maps, particles, decals, and lights in 2D.                                     |

```blood
let eye = bitey.render.spawn_camera(mut engine, mut scene, bitey.render.Camera {}, bitey.Transform.new(0.0, 3.0, 8.0).looking_at(bitey.Vec3 {}, bitey.Vec3.UP))
let sun = bitey.render.spawn_light(mut engine, mut scene, bitey.render.Light { kind: .Directional, intensity: 3.0, shadows: true }, bitey.Transform.new(2.0, 4.0, 3.0).looking_at(bitey.Vec3 {}, bitey.Vec3.UP))
let mesh = assets.meshes.add(bitey.content.Mesh.sphere(1.0, 32, 48))
let material = assets.materials.add(bitey.content.Material { color: bitey.Color.hex(0xE8743B), roughness: 0.4 })
let ball = bitey.render.spawn_mesh(mut engine, mut scene, mesh, material, bitey.Transform {})
```

`spawn_sprite` does the same for a `Sprite`.
A world with the fields `engine` and `scene` gets them as methods with `@derive(bitey.render.Staged)`: `w.spawn_mesh(mesh, material, at)`.

A black picture mostly means one of these: there is no camera, there is no light, the camera looks away, or `bitey.transform.Systems` and `FrameSystems` don't run, so that no transform reaches the renderer.
A pink cube is a model whose file is missing.

## 2D

Use a camera with `projection: .Orthographic { height: 720.0, near: 0.0, far: 2000.0 }` at `z = 1000`, so that one unit is one pixel of a window 720 high.
Sprites with a higher `order` are drawn later, and `crisp: true` keeps pixel art sharp.
`bitey.render.SpritePlayer` plays the frames of a sheet, and `bitey.render.animate` moves it on.
`bitey.render.Text.new("3 gems", 24.0, color)` in `scene.texts` is text in the world, and `Text.from_spans` takes `bitey.text.Span`s with colors and sizes of their own.
`examples/flat2d` has sheets, nine slices, tile maps, collisions with tiles, paths, and lights.

## The look

`scene.settings.look` holds what fills the picture: `ambient`, `environment` (an HDR picture that lights the scene, with a strength and a turn), `air` (the sky that the engine computes), `fog`, `volume`, `bloom`, `occlusion`, and `exposure`.
The ones that are an `Option` are off while they are `.None`.
`scene.settings` also has the shadows and the smoothing of edges.
`Camera.look` replaces the look for one camera.
`Camera.sharpness` picks the anti-aliasing: `.Fxaa`, `.Smaa`, `.Temporal`, `.Upscaled` for a small `Camera.scale`, or `.Dlss`, which [platforms.md](platforms.md) explains.
Everything that is off costs next to nothing.

For a still picture, `Camera.gather` follows whole paths of light: `camera.gather = .Some(bitey.render.Gather {})`.
It is slow, needs a GPU that can trace rays, gets cleaner while nothing moves, and with `Camera.focus` it looks through a lens of real size.
`examples/still_life` shows a scene that looks like a photograph, and `examples/rays` the rest.

## Animation

`bitey.render.spawn_model` puts a loaded model into the world, or gives `.None` when it isn't loaded, and a `bitey.render.Player` in `scene.players` says which clip it plays.
`player.start(clip, bitey.render.Play { fade: 0.2, repeat: .Once })` starts one, and `player.play(clip)` keeps it when it plays already.
`bitey.render.animate(mut engine, mut scene, assets)` runs once a frame, before the frame's transforms.
`examples/animation` has blending, masks, events, root motion, and graphs.

## Lines

`scene.lines.line(from, to, color)` and its neighbors draw for one frame; call `scene.lines.clear()` at the start of each.
They are the fastest way to see what a system thinks.

## Shaders

A material kind replaces parts of the shader in WGSL, with a row of data for each material:

```blood
@derive(Copy, bitey.gpu.Row) pub struct Ripple { pub height: f32, pub speed: f32 }

const RIPPLE: str = """
fn displace(in: VertexIn, row: Ripple) -> VertexIn {
    var out = in;
    out.position += in.normal * sin(in.time * row.speed) * row.height;
    return out;
}
"""

let ripple = renderer.add_kind_of<Ripple>(bitey.render.MaterialKind { name: "ripple", displace: .Some(RIPPLE) })
let water = bitey.content.Material { roughness: 0.2 }
bitey.render.use_kind(mut water, ripple, Ripple { height: 0.1, speed: 2.0 })
```

`surface` changes the surface before it is lit, and `shade` replaces the light.
In `displace`, use `in.time` instead of `view.time`: the engine also asks where the vertex was a frame ago, and moving edges stay sharp only when that is right.
In `surface`, start from `standard_surface(in)` or `blank_surface()`; a zeroed `Surface` gets no light.
`Renderer.add_pass` adds a pass of your own over the picture, and `examples/shaders` has one of each.

## Clicking on things

`bitey.render.Picker` finds the mesh, sprite, tile, or text under the pointer, and `ui.point` does that while it respects the UI on top; see `examples/picking`.
`bitey.Ray` and the shapes in `bitey` cover the rest; [physics.md](physics.md) is for bodies that fall, collide, and hang from joints.
