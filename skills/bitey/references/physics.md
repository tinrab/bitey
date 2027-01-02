# Physics

`bitey.physics` is a package of its own over the solver bbox3d, in 3D and 2D.
`examples/physics` in the engine's repository has a small program for every part named here.

## Setup

Name `bitey.physics` in your code, and `"$BITEY_TOOLS/game/deps" .` adds the package to `package.blood`, and the approval that its solver needs to `workspace.blood`; then run `blood pkg lock`.
By hand, the approval is `Grant { source: .Git { url: "https://github.com/Joseluk/bbox3d.git", path: "pkg/bbox3d" }, via: ["bitey.physics", "bbox3d"], caps: [.Scheduler] }` in the `grants` of the workspace.

The world of the package goes into your world, and its solids stay outside, like other assets:

```blood
@derive(bitey.World, Default) pub struct World {
    pub engine: bitey.engine.World
    pub physics: bitey.physics.World
}

@derive(bitey.Systems)
pub service Tick {
    fn world(mut w: World, solids: bitey.content.Assets<bitey.physics.Solid>)
    @bitey.include(run: bitey.physics.Systems.run, plan: bitey.physics.Systems.plan, lent: bitey.physics.Systems.lent)
    fn physics(mut physics: bitey.physics.World, mut engine: bitey.engine.World, solids: bitey.content.Assets<bitey.physics.Solid>)
    @bitey.include(run: bitey.transform.Systems.run, plan: bitey.transform.Systems.plan, lent: bitey.transform.Systems.lent)
    fn transforms(mut engine: bitey.engine.World)
    @bitey.reaps fn reap(mut w: World)
}
```

Put it before the transforms, and put the systems that read its events after it.
`bitey.physics.ThreadSystems` in its place uses all threads and gives the same result.

```blood
let crate = w.engine.entities.spawn_in(CRATE)
w.engine.transforms.insert(crate, bitey.Transform.new(0.0, 5.0, 0.0))
w.physics.bodies.insert(crate, bitey.physics.Body {})
w.physics.colliders.insert(crate, bitey.physics.Collider.new(bitey.physics.Shape.cube(1.0)))
```

A collider without a body stands still, which is right for floors and walls.
A collider on a child of a body belongs to that body, so a table is one body with five colliders below it.

## Who moves what

- A `Dynamic` body is moved by the solver, which writes its transform every tick.
  Writing the transform yourself puts the body there and keeps its speed; `physics.teleport` also stops the drawing from blending the way there.
  Move bodies that joints hold together in the same tick, such as a car and its wheels.
- A `Kinematic` body is moved by you: write its transform, and it pushes what is in the way at the speed that takes.
- A `Static` body stands still.
- `physics.velocities` is a column that you add where you want it: it says the speed after each tick, and writing it changes the speed.
  `physics.speed_at(row, at)` reads the speed of any body, and `physics.mass(row)` its mass.
- Queries see the world as the last tick left it; after spawning things in the same tick, call `physics.settle(engine, solids)` first.
  Forces and moves of kinematic bodies wait for the tick itself.
- Bodies that lie still fall asleep.
  Changing a component wakes them, and so does what touches them.

## Units

Lengths, speeds, and forces are in the units of your game, and `settings.units` says how many of them make a meter, such as 60 for a game in pixels.
Only `settings.gravity` is always in m/s², so leave it alone when you change the units.
Set `settings.flat` for 2D: bodies then stay in their plane and only turn in it, and `z` is still yours for the drawing order: bodies meet whatever their `z` is.

## Shapes

`Shape` has `Sphere`, `Box`, `Capsule`, `Cylinder`, and `Cone` along Y, and `Solid` for everything else:

| Solid                                        | For                                                            |
| -------------------------------------------- | -------------------------------------------------------------- |
| `Solid.hull(points)`, `Solid.hull_of(mesh)`  | A shape without dents; the only solid that a moving body takes |
| `Solid.mesh(points, indices)`, `mesh_of`     | Levels, from triangles                                         |
| `Solid.heights(heights, columns, spacing)`   | Land                                                           |
| `Solid.group(pieces, solids)`                | Many simple shapes that stand still, as one                    |
| `Solid.polygon`, `Solid.chain`               | 2D shapes and ground                                           |
| `Solid.rects(map.solid_rects(flags), depth)` | A tile map                                                     |

Give all polygons the same depth, larger than the largest of them.

## Joints

A joint is a component on any entity, and it goes away with it:

```blood
let hinge = bitey.physics.Joint.between(w.engine, .Some(wall), door, at, bitey.Vec3.Y, bitey.physics.JointKind.HINGE)
w.physics.joints.insert(row, hinge)
```

`.None` as the first body means the world itself.
`Joint.wheel` makes the wheel of a car, `Joint.drag` pulls a body to a point, and `breaks_at` is the force in newtons at which a joint breaks.
Changing a motor, a limit, or a spring with `joints.edit` keeps the joint as it is.

`physics.start_ragdoll(engine, root)` turns a tree of entities into bodies and joints, and `stop_ragdoll` gives it back to its animation.

## Characters

`Character` moves a capsule without a body, up steps and ramps, and along moving ground:

```blood
w.physics.characters.edit(player) { mut c => c.wish = bitey.Vec3 { x: way.x * 5.0, z: -way.y * 5.0 } }
if w.engine.input.pressed(bitey.Key.SPACE) { w.physics.jump(player, 5.5) }
```

The transform is the middle of the capsule, `ground` says what it stands on, and `resize` makes it crouch.

## Events and queries

`touches`, `hits`, `crossings` of sensors, `breaks` of joints, and `faults` are events of one tick.
Touches and hits come only from colliders whose `reports` ask for them.
**Read `faults` while you develop**: it says which entity the solver refused, and why.

```blood
for f in w.physics.faults.now { log("${f.who}: ${f.reason.message()}") }
if w.physics.cast_ray(ray, 50.0, bitey.physics.Filter { skip: .Some(player) }) is .Some(hit) { … }
```

`cast_ray`, `cast_shape`, `overlap`, and `nearest` give answers in the same order on every computer.
To probe with a hull, pass the solids too: `physics.overlap(probe, filter, .Some(solids))`.

## Looking inside

`physics.lines(solids)` gives the shapes as lines; pass each to `scene.lines.line(line.from, line.to, line.color)`.
`physics.counts()` has the numbers of bodies and contacts.
`physics.solver.raw` is the world of bbox3d itself, for what the package leaves out.

## Common mistakes

- Bodies fall through a floor: the floor has a `Body {}`, which is dynamic, or it is a mesh whose triangles face down.
- Nothing moves: the list isn't in the tick, or the world is paused.
- A tower shakes: raise `settings.steps`, or make the bodies closer in weight.
- The camera shakes while it follows a body: follow `engine.global_at(row, engine.time.overstep)` in the frame, not the transform.
- A saved game continues almost the same, but not exactly: set `settings.saving` to `Exact`, which makes larger files.

Show `bitey.physics.NOTICE` in the credits of a game that uses this package.
