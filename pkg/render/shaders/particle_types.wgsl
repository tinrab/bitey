struct Particle {
    at: vec3f,
    age: f32,
    velocity: vec3f,
    info: u32,
    life: f32,
    angle: f32,
    turn: f32,
    seed: u32,
}

struct ParticleEmitter {
    before: vec3f,
    speed: f32,
    at: vec3f,
    spread: f32,
    up: vec3f,
    gravity: f32,
    right: vec3f,
    drag: f32,
    shape_size: vec3f,
    shape: u32,
    life: f32,
    size: f32,
    size_end: f32,
    glow: f32,
    color: vec4f,
    color_end: vec4f,
    angle: f32,
    angle_spread: f32,
    turn: f32,
    turn_spread: f32,
    stretch: f32,
    life_spread: f32,
    speed_spread: f32,
    flags: u32,
    sheet: vec4f,
    steps: vec4f,
    image: u32,
    first_frame: u32,
    frames: u32,
    frame_mode: u32,
    shift: vec3f,
    shift_unused: f32,
}

const PARTICLE_ALIVE: u32 = 0x10000u;
const PARTICLE_ALONG: u32 = 1u;
const PARTICLE_OUTWARD: u32 = 2u;
const PARTICLE_CRISP: u32 = 4u;
const PARTICLE_ANY_FRAME: u32 = 8u;
const PARTICLE_LIT: u32 = 16u;

fn particle_emitter(info: u32) -> u32 {
    return info & 0xffffu;
}
