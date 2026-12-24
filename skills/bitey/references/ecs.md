# The ECS

[ecs_guide.blood](../examples/ecs_guide.blood) is a complete program with a plugin, events, and lists.
`examples/ecs` in the engine's repository has one small program for every part named here.

## Storage

| Type                               | For                                                                                       |
| ---------------------------------- | ----------------------------------------------------------------------------------------- |
| `bitey.Column<T>`                  | A component that many entities have; rows sit in pages of 1,024.                          |
| `bitey.Sparse<T>`                  | A component that few entities have.                                                       |
| `bitey.Tree<bitey.ChildOf>`        | Parents and children in an order; `engine.children` is one.                               |
| `bitey.Links<T>`, `bitey.Graph<T>` | Other relations: one target for each row, or many with a value.                           |
| `bitey.Events<T>`                  | Events of ticks.                                                                          |
| `bitey.FrameEvents<T>`             | Events of ticks that a frame reads, such as sounds; `bitey.World.turn_frame` clears them. |
| `bitey.State<S>`                   | A state such as menu or playing.                                                          |
| Any other type                     | A resource.                                                                               |

```blood
let i = w.engine.entities.spawn_in(ENEMY)
w.engine.transforms.insert(i, bitey.Transform.new(0.0, 1.0, 0.0))
w.healths.insert(i, Health { left: 10 })

if w.healths.get(i) is .Some(health) { total += health.left }

w.healths.edit(i) { mut health => health.left -= 1 }

w.healths.remove(i)
w.engine.entities.despawn(i)
```

Inserting, removing, and spawning happen at once.
`spawn()` puts an entity into the mixed group, and `spawn_in(ENEMY)` into a group of its kind; `ENEMY` is a small `u64` of yours.
`despawn` marks an entity; `bitey.reap` takes it away at the end of the tick, with its children and all their components.
Call `bitey.doom` earlier only when systems before `reap` must see the marked children too.

A row number is used again after its entity is gone.
Store `entities.at(i)`, a `bitey.Entity`, and turn it back with `if entities.row(e) is .Some(i)`.

## Loops

```blood
for i in w.healths.rows().with(w.engine.transforms).without(w.asleep) { }
```

`rows()` goes over the rows that a column has, `with` and `without` narrow it, and `or` widens it.
`column.only()` is the row of a component that one entity has, such as the player.

Prefer `@derive(bitey.Each)` for anything that runs over many rows:

```blood
@derive(bitey.Each)
pub fn climb(mut place: Place, speed: Speed, @bitey.Each(is: .Row) i: u64, @bitey.Each(is: .Shared) land: Land, @bitey.Each(is: .Out) mut falls: Vec<Fall>) { }
```

- A plain parameter is a component of the row; a row runs only when it has all of them.
- `is: .Shared` is a resource to read, `is: .Row` the row number, and `is: .Out` something to add to: a `Vec` or a type with `bitey.Gather`, which is put together in the order of the rows.
- `climb.each` loops on one thread, and `climb.par` on many with the same result.
  Small jobs stay on one thread by themselves; `@bitey.Each(cost: 40)` on a parameter says that a row is heavy.
- `_off: bitey.Without<Frozen>` and `_on: bitey.With<Armor>` filter the rows, and an `Option<view T>` is a component that may be missing.
- A component that sits in another kind of column says so: `@bitey.Each(from: .Sparse)`, or `.Tree` and `.Links` for filters.
- A shared parameter can't also be written by the same function.

## Lists

```blood
@derive(bitey.Systems)
pub service Tick {
    fn world(mut w: World)
    @bitey.add(call: steer) fn steer(p: steer.Inputs)
    @bitey.add(call: climb.par) fn climb(p: climb.Inputs)
    @bitey.add(call: chime, when: at_noon) fn chime(p: chime.Inputs, when: at_noon.Asks)
    @bitey.include(run: weather.Systems.run, plan: weather.Systems.plan, lent: weather.Systems.lent)
    fn weather(mut weather: weather.World)
    @bitey.reaps fn reap(mut w: World)
}
```

- `fn world` names the world of the list.
  The parameters of the systems are found in it by their type, through the worlds inside it too.
- Whole functions, `each`, and `par` take `NAME.Inputs`; a list with `par` runs with `needs { std.tasks.Tasks }`.
- `when:` on a system or an included list names a function that returns `bool` and has `@derive(bitey.Condition)`; the parameter `at_noon.Asks` finds what it reads.
- `bitey.include` puts the list of a plugin into this one.
- One type may stand for one field only, so give two counters two types.
- A system that takes the whole `mut w: World` can do anything.
  Use it for spawning and for rare work.
- `@bitey.reaps` ends the tick: it takes despawned entities away and clears old events.

`Tick.step(mut w)` runs the list once.
`Tick.entries()` gives the systems, and `Tick.run(entry.id, mut w)` runs one, so stepping, timing, and skipping systems is a loop of your own.

Threads split the work inside a system.
For systems that are heavy and share nothing, derive `bitey.Waves` instead of `bitey.Systems`, and say what they cost with `@bitey.add(call: trade, cost: 400000)`.
`let plan = Day.waves()` is made once, and `Day.step(mut w, mut plan)` runs them side by side with the same result; see `examples/ecs/side_by_side.blood`.

## Events and changes

`events.send(value)` reaches the systems after it in the same tick, and the ones before it in the next tick.
Read them with `for e in events.now`.

`column.news_words(mut seen)` gives the pages' words that may have changed since the last look, and `bitey.Watch` the exact entities that came and went.
Call them after `reap`.

## Observers, commands, and hooks

For things that differ for every entity, such as a mine that explodes when it is pressed, see `examples/ecs/observers.blood` (`bitey.On`, `bitey.Acts`).
For changes that threads record and one place applies, see `recorded_commands.blood` (`bitey.Commands`, `bitey.Parts`).
For an index that must follow a component, see `component_hooks.blood`.
They cost more than a column, so keep hot loops on columns.

## Plugins

A plugin is a namespace with a `World` and a `Systems` list.
A game adds a field of that world to its own and includes the list.
What the plugin needs from outside, such as the entities or the time, are further parameters of `fn world`.
