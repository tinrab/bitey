<p align="center">
    <img src="assets/logo.svg" alt="Bitey" width="480">
</p>

<h2 align="center">
    Data-driven game engine written in Blood, made for you and AI.
</h2>

<p align="center">
    <a href="https://github.com/tinrab/bitey/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/tinrab/bitey/ci.yml?branch=main&style=flat-square&label=ci"></a>
    <a href="https://github.com/tinrab/bitey/tags"><img alt="Latest release" src="https://img.shields.io/github/v/tag/tinrab/bitey?sort=semver&style=flat-square&label=release&color=e61928"></a>
    <a href="https://github.com/anomalyco/blood"><img alt="Blood version" src="https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Ftinrab%2Fbitey%2Fmain%2Fworkspace.blood&search=toolchain%3A%20%22%28%5B0-9.%5D%2B%29%22&replace=%241&style=flat-square&label=blood&color=e61928"></a>
    <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-e61928?style=flat-square"></a>
    <br>
</p>

<p align="center">
    <a href="#use-it-with-an-ai-agent">AI agents</a> / <a href="#getting-started">Getting started</a> / <a href="examples/README.md">Examples</a> / <a href="skills/bitey/SKILL.md">Skill</a>
</p>

<p align="center">
    Built on the works of the <a href="https://bevy.org">Bevy</a> developers.
</p>

Bitey makes 2D and 3D games, tools, and other interactive programs, and it is built around its ECS.
A world is a plain struct, systems are plain functions, and Blood writes the loops at compile time, on one thread or on many.

Features:

- **ECS:** columns, events, hierarchies, observers, and system lists, without registering anything.
- **3D:** physically based materials, many lights, soft shadows, fog, reflections, ray tracing, and a path tracer for still pictures.
- **2D:** sprites, tile maps, shapes, particles, and lights with shadows.
- **Physics:** bodies, joints, characters, cars, and ragdolls in 3D and 2D, over [bbox3d](https://github.com/Joseluk/bbox3d).
- **DLSS:** upscaling, ray reconstruction, and frame generation on RTX cards, with NVIDIA's SDK, which you get from NVIDIA.
- **Animation:** blending, masks, graphs, root motion, and clips that fit other bodies.
- **UI:** widgets, themes, docking, and text in many scripts, from Arabic to Thai.
- **Content:** glTF models, images, sounds, scenes, and saves.
- **Tools:** an inspector, hot reload, and remote control, so that you or an agent can look into a running game.

It is made for Linux, macOS, Windows, browsers, and phones, over Vulkan, Metal, DirectX 12, and WebGPU.

## Use it with an AI agent

1. Install [Blood](https://github.com/anomalyco/blood).
2. Give your agent the skills for the language and the engine:

```sh
npx skills add anomalyco/blood
npx skills add tinrab/bitey
```

3. Ask for a game:

```text
Build a pong game in Blood and Bitey game engine.
Make it as insane as you can think of.
If I find it boring, you will be fired.
See blood and bitey skills.
```

The skill shows the agent how to start a project, play it without a window, look at pictures of it, and press its buttons through remote control.

## Screenshots

<p align="center">
    <img src="docs/still-life.jpg" alt="An old camera, a compass, and a watch on a table, drawn by the path tracer" width="49%">
    <img src="docs/strategy-game.jpg" alt="A strategy game with a base, troopers, and a map" width="49%">
</p>

<p align="center">
    <img src="docs/platformer.jpg" alt="A pixel art platformer on the roofs of a city at sunset" width="49%">
    <img src="docs/inspector.jpg" alt="The inspector with a selected ring in a garden" width="49%">
</p>

<p align="center">
    <img src="docs/mirrors.jpg" alt="Balls between mirrors, with reflections from traced rays" width="49%">
    <img src="docs/lights-2d.jpg" alt="A cave in 2D with torches and shadows" width="49%">
</p>

<p align="center">
    <img src="docs/lighthouse.jpg" alt="A lighthouse on a small island at night" width="49%">
    <img src="docs/ui.jpg" alt="A page with every widget of the UI" width="49%">
</p>

All of them come from the [examples](examples/README.md).

## Getting started

### Install

You need the latest [Blood](https://github.com/anomalyco/blood#get-started), on any system it supports.

```sh
blood pkg add https://github.com/tinrab/bitey.git --branch=main --name=bitey --path=pkg/bitey --caps=Clock,Env,Fs,Scheduler,Stdio
```

This adds the core to your project: the ECS, math, time, input, and saves, which need no window and no other library.
For a [release](https://github.com/tinrab/bitey/tags) instead of the newest commit, write `--tag=NAME` in place of `--branch=main`.

A game with a window uses most of the engine's packages, so let a script write its project:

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

Such a game also needs these libraries: [SDL3](https://github.com/libsdl-org/SDL) 3.4 or newer, [bgpu](https://github.com/Joseluk/bgpu) or [`wgpu-native`](https://github.com/gfx-rs/wgpu-native), and on Linux the Vulkan loader with a driver for your GPU.

### Run the examples

In the clone, with the libraries from above:

```sh
just example skirmish            # a small strategy game
just example showcase teatime    # a platformer
just example solid3d             # list the examples of a folder
```

[`examples/`](examples/README.md) has a few hundred of them.

### Design

**Entities** are numbers, **components** are plain structs, and a **world** keeps each kind of component in a column.
Any other field of the world is a **resource**, a value that exists once:

```blood
@derive(Copy, Default) pub struct Velocity { pub y: f32 = 0.0 }
@derive(Copy, Default) pub struct Gravity { pub pull: f32 = 9.81 }

@derive(bitey.World, Default) pub struct World {
    pub engine: bitey.engine.World
    pub velocities: bitey.Column<Velocity>
    pub gravity: Gravity
}
```

A **system** is a function.
This one is written for a single entity, and `bitey.Each` makes the loop over all that have a transform and a velocity:

```blood
@derive(bitey.Each)
pub fn fall(
    mut at: bitey.Transform,
    mut velocity: Velocity,
    @bitey.Each(is: .Shared) gravity: Gravity,
    @bitey.Each(is: .Shared) time: bitey.Time,
) {
    velocity.y -= gravity.pull * time.delta
    at.translation.y += velocity.y * time.delta
}
```

A **list** says which systems run, in which order.
Write `fall.par` instead of `fall.each`, and the loop runs on many threads:

```blood
@derive(bitey.Systems)
pub service Tick {
    fn world(mut w: World)
    @bitey.add(call: fall.each) fn fall(p: fall.Inputs)
    @bitey.reaps fn reap(mut w: World)
}
```

Then spawn entities and run **ticks**, which all have the same length:

```blood
let w = World.default()
for height in [10.0f32, 20.0, 30.0] {
    let ball = w.engine.entities.spawn_in(BALL)
    w.engine.transforms.insert(ball, bitey.Transform.new(0.0, height, 0.0))
    w.velocities.insert(ball, Velocity {})
}
for _ in 0..60 {
    bitey.step_frame(mut w.engine, 1.0 / 60.0, [])
    while bitey.begin_tick(mut w.engine) { Tick.step(mut w) }
}
```

`just example falling` runs [this program](examples/falling/main.blood), and [`examples/cube`](examples/cube/main.blood) adds a window, a camera, and a light.
