#import bitey::particle_types
#import bitey::noise

struct ParticleStep {
    delta: f32,
    spawned: u32,
    jobs: u32,
    slots: u32,
}

struct ParticleJob {
    start: u32,
    first: u32,
    capacity: u32,
    head: u32,
    emitter: u32,
    seed: u32,
    interval: f32,
    phase: f32,
}

@group(0) @binding(0) var<uniform> step: ParticleStep;
@group(0) @binding(1) var<storage, read> emitters: array<ParticleEmitter>;
@group(0) @binding(2) var<storage, read> jobs: array<ParticleJob>;
@group(0) @binding(3) var<storage, read_write> particles: array<Particle>;

fn particle_unit(state: ptr<function, u32>) -> f32 {
    *state = mixed_bits(*state);
    return f32(*state >> 8u) / 16777216.0;
}

fn particle_direction(up: vec3f, spread: f32, across: f32, around: f32) -> vec3f {
    let height = mix(1.0, cos(spread), across);
    let radius = sqrt(max(1.0 - height * height, 0.0));
    let angle = around * 6.2831853;
    let helper = select(vec3f(1.0, 0.0, 0.0), vec3f(0.0, 0.0, 1.0), abs(up.x) > 0.7);
    let side = normalize(cross(up, helper));
    let other = cross(side, up);
    return up * height + (side * cos(angle) + other * sin(angle)) * radius;
}

fn particle_ball(state: ptr<function, u32>) -> vec3f {
    let height = particle_unit(state) * 2.0 - 1.0;
    let angle = particle_unit(state) * 6.2831853;
    let radius = sqrt(max(1.0 - height * height, 0.0));
    return vec3f(radius * cos(angle), height, radius * sin(angle));
}

fn particle_start(emitter: ParticleEmitter, state: ptr<function, u32>) -> vec3f {
    let size = emitter.shape_size;
    var local = vec3f(0.0);
    switch emitter.shape {
        case 1u: {
            let direction = particle_ball(state);
            local = direction * size.x * pow(particle_unit(state), 0.3333333);
        }
        case 2u: {
            local = particle_ball(state) * size.x;
        }
        case 3u: {
            let x = particle_unit(state) - 0.5;
            let y = particle_unit(state) - 0.5;
            let z = particle_unit(state) - 0.5;
            local = vec3f(x, y, z) * size;
        }
        case 4u, 5u: {
            let angle = particle_unit(state) * 6.2831853;
            let inner = max(size.x - size.y, 0.0);
            let radius = sqrt(mix(inner * inner, size.x * size.x, particle_unit(state)));
            let flat = vec2f(cos(angle), sin(angle)) * radius;
            local = select(vec3f(flat, 0.0), vec3f(flat.x, 0.0, flat.y), emitter.shape == 4u);
        }
        case 6u: {
            local = vec3f((particle_unit(state) - 0.5) * size.x, 0.0, 0.0);
        }
        default: {
        }
    }
    return emitter.right * local.x + emitter.up * local.y + cross(emitter.right, emitter.up) * local.z;
}

@compute @workgroup_size(64)
fn advance(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= step.slots {
        return;
    }
    var particle = particles[id.x];
    if particle.info == 0u {
        return;
    }
    let emitter = emitters[particle_emitter(particle.info)];
    particle.age += step.delta / max(particle.life, 0.0001);
    particle.angle += particle.turn * step.delta;
    if particle.age >= 1.0 {
        particles[id.x].info = 0u;
        return;
    }
    let fall = vec3f(0.0, -emitter.gravity, 0.0);
    particle.at += emitter.shift + particle.velocity * step.delta + 0.5 * step.delta * step.delta * fall;
    particle.velocity = (particle.velocity + fall * step.delta) * exp(-emitter.drag * step.delta);
    particles[id.x] = particle;
}

@compute @workgroup_size(64)
fn spawn(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= step.spawned {
        return;
    }
    var low = 0u;
    var high = step.jobs;
    while high - low > 1u {
        let middle = (low + high) / 2u;
        if jobs[middle].start <= id.x {
            low = middle;
        } else {
            high = middle;
        }
    }
    let job = jobs[low];
    let index = id.x - job.start;
    let emitter = emitters[job.emitter];
    var random = mixed_bits(job.seed + index);
    let seconds = (f32(index) + job.phase) * job.interval;
    let share = mix(1.0 - saturate(emitter.life_spread), 1.0, particle_unit(&random));
    let life = max(emitter.life * share, 0.0001);
    let slot = job.first + (job.head + index) % job.capacity;
    var particle: Particle;
    particle.age = seconds / life;
    if particle.age >= 1.0 {
        particles[slot].info = 0u;
        return;
    }
    let across = particle_unit(&random);
    let around = particle_unit(&random);
    let speed = emitter.speed * mix(1.0 - emitter.speed_spread, 1.0 + emitter.speed_spread, particle_unit(&random));
    let offset = particle_start(emitter, &random);
    var toward = emitter.up;
    if (emitter.flags & PARTICLE_OUTWARD) != 0u && dot(offset, offset) > 0.0000001 {
        toward = normalize(offset);
    }
    let start = particle_direction(toward, emitter.spread, across, around) * speed;
    let fall = vec3f(0.0, -emitter.gravity, 0.0);
    let back = saturate(seconds / max(step.delta, 0.000001));
    particle.at = mix(emitter.at, emitter.before, back) + offset + start * seconds + 0.5 * seconds * seconds * fall;
    particle.velocity = start + fall * seconds;
    particle.info = PARTICLE_ALIVE | job.emitter;
    particle.life = life;
    particle.turn = emitter.turn + emitter.turn_spread * (particle_unit(&random) * 2.0 - 1.0);
    particle.angle = emitter.angle + emitter.angle_spread * (particle_unit(&random) * 2.0 - 1.0) + particle.turn * seconds;
    particle.seed = random;
    particles[slot] = particle;
}
