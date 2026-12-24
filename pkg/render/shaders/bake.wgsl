#import bitey::core
#import bitey::equirect
#import bitey::turn
#import bitey::rays::trace

struct BakeJob {
    first: u32,
    count: u32,
    samples: u32,
    start: u32,
    bounces: u32,
    lights: u32,
    sky: u32,
    brightest: f32,
    ambient: vec3f,
    strength: f32,
    turn: vec4f,
    spare_c: f32,
    seed: u32,
    spare_a: u32,
    spare_b: u32,
    box_turn: vec4f,
}

struct BakePoint {
    position: vec3f,
    normal: u32,
    face: u32,
    size: f32,
    at: u32,
    layers: u32,
}

struct BakeLight {
    position: vec3f,
    range: f32,
    color: vec3f,
    kind: u32,
    direction: vec3f,
    spot_scale: f32,
    right: vec3f,
    spot_offset: f32,
    up: vec3f,
    size: f32,
    baked: u32,
    picture: u32,
    narrow: f32,
    layers: u32,
}

struct BakeSeen {
    light: vec3f,
    behind: f32,
}

@group(1) @binding(1) var<uniform> bake: BakeJob;
@group(1) @binding(2) var<storage, read> bake_points: array<BakePoint>;
@group(1) @binding(3) var<storage, read_write> bake_sums: array<vec4f>;
@group(1) @binding(4) var<storage, read> bake_lights: array<BakeLight>;
@group(1) @binding(5) var bake_sky: texture_2d<f32>;
@group(1) @binding(6) var bake_sampler: sampler;

const BAKE_PI: f32 = 3.14159265358979;
const BAKE_SUN: u32 = 0u;
const BAKE_SPOT: u32 = 2u;
const BAKE_PANEL: u32 = 3u;
const BAKE_DOUBLE: u32 = 4u;

var<private> bake_state: u32;

fn bake_random() -> f32 {
    bake_state = bake_state * 747796405u + 2891336453u;
    let word = ((bake_state >> ((bake_state >> 28u) + 4u)) ^ bake_state) * 277803737u;
    return f32(((word >> 22u) ^ word) >> 8u) / 16777216.0;
}

fn bake_hash(value: u32) -> u32 {
    var v = value * 747796405u + 2891336453u;
    v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u;
    return (v >> 22u) ^ v;
}

fn bake_spread(index: u32, shift: vec2f) -> vec2f {
    let low = vec2u(index * 3242174889u, index * 2447445414u);
    return fract(vec2f(low) * 2.3283064365386963e-10 + shift);
}

fn bake_across(normal: vec3f) -> mat3x3f {
    let up = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(normal.y) > 0.9);
    let side = normalize(cross(up, normal));
    return mat3x3f(side, cross(normal, side), normal);
}

fn bake_cosine(normal: vec3f, pick: vec2f) -> vec3f {
    let reach = sqrt(pick.x);
    let turn = pick.y * 2.0 * BAKE_PI;
    return normalize(bake_across(normal) * vec3f(reach * cos(turn), reach * sin(turn), sqrt(max(1.0 - pick.x, 0.0))));
}

fn bake_ball(pick: vec2f) -> vec3f {
    let z = 1.0 - 2.0 * pick.x;
    let reach = sqrt(max(1.0 - z * z, 0.0));
    let turn = pick.y * 2.0 * BAKE_PI;
    return vec3f(reach * cos(turn), z, reach * sin(turn));
}

fn bake_brightness(color: vec3f) -> f32 {
    return dot(color, vec3f(0.2126, 0.7152, 0.0722));
}

fn bake_open_sky(direction: vec3f, level: f32) -> vec3f {
    if bake.sky == 0u {
        return bake.ambient;
    }
    let way = turned(bake.turn, direction);
    let height = f32(textureDimensions(bake_sky).y);
    var uv = equirect_uv(way);
    let margin = 0.5 * exp2(level) / height;
    uv.y = clamp(uv.y, margin, 1.0 - margin);
    return bake.ambient + textureSampleLevel(bake_sky, bake_sampler, uv, level).rgb * bake.strength;
}

const BAKE_EVERY: u32 = 0xffffffffu;

struct BakeAim {
    toward: vec3f,
    away: f32,
    light: vec3f,
    layers: u32,
}

fn bake_picture(row: BakeLight, offset: vec3f) -> vec3f {
    if row.picture == 0u {
        return vec3f(1.0);
    }
    let across = vec2f(dot(offset, row.right), -dot(offset, row.up));
    var uv = across + 0.5;
    if row.kind == BAKE_SPOT {
        let ahead = max(dot(offset, row.direction), 0.000001);
        uv = clamp(across * row.narrow / ahead * 0.5 + 0.5, vec2f(0.002), vec2f(0.998));
    } else if row.kind != BAKE_SUN {
        let d = offset / max(length(offset), 0.000001);
        uv = equirect_uv(vec3f(dot(d, row.right), dot(d, row.up), -dot(d, row.direction)));
        uv.y = clamp(uv.y, 0.002, 0.998);
    }
    return texture_color_at(row.picture, uv, 0.0).rgb;
}

fn bake_aim(row: BakeLight, position: vec3f, normal: vec3f) -> BakeAim {
    var out: BakeAim;
    if row.kind == BAKE_SUN {
        var toward = -row.direction;
        if row.size > 0.0 {
            let turn = bake_random() * 2.0 * BAKE_PI;
            let reach = sqrt(bake_random()) * row.size;
            toward = normalize(bake_across(toward) * vec3f(cos(turn) * reach, sin(turn) * reach, 1.0));
        }
        out.toward = toward;
        out.away = 1.0e6;
        out.light = row.color * max(dot(normal, toward), 0.0);
        if any(out.light > vec3f(0.0)) {
            out.light *= bake_picture(row, position - row.position);
        }
        return out;
    }
    var spot = row.position;
    var facing = 1.0;
    var picture = vec3f(1.0);
    if row.kind == BAKE_PANEL {
        let place = vec2f(bake_random(), bake_random());
        spot += row.right * (place.x - 0.5) + row.up * (place.y - 0.5);
        if row.picture != 0u {
            picture = texture_color_at(row.picture, clamp(1.0 - place, vec2f(0.002), vec2f(0.998)), 0.0).rgb;
        }
    } else if row.size > 0.0 {
        spot += bake_ball(vec2f(bake_random(), bake_random())) * row.size;
    }
    let offset = spot - position;
    let squared = dot(offset, offset);
    let away = sqrt(squared);
    out.toward = offset / max(away, 0.0001);
    out.away = away;
    let ratio = squared / max(row.range * row.range, 0.000001);
    let window = saturate(1.0 - ratio * ratio);
    var strength = window * window / max(squared, 0.0001);
    if row.kind == BAKE_SPOT {
        let cone = saturate(-dot(row.direction, out.toward) * row.spot_scale + row.spot_offset);
        strength *= cone * cone;
    }
    if row.kind == BAKE_PANEL {
        facing = max(-dot(row.direction, out.toward), 0.0);
    }
    out.light = row.color * picture * strength * facing * max(dot(normal, out.toward), 0.0);
    if row.kind != BAKE_PANEL && any(out.light > vec3f(0.0)) {
        out.light *= bake_picture(row, position - row.position);
    }
    return out;
}

fn bake_direct(position: vec3f, normal: vec3f, only_baked: bool, layers: u32) -> vec3f {
    var total = 0.0;
    var kept: BakeAim;
    var weight = 0.0;
    for (var i = 0u; i < bake.lights; i += 1u) {
        if (only_baked && bake_lights[i].baked == 0u) || (bake_lights[i].layers & layers) == 0u {
            continue;
        }
        let aim = bake_aim(bake_lights[i], position, normal);
        let one = bake_brightness(aim.light);
        if one <= 0.0 {
            continue;
        }
        total += one;
        if bake_random() * total < one {
            kept = aim;
            kept.layers = bake_lights[i].layers;
            weight = one;
        }
    }
    if weight <= 0.0 {
        return vec3f(0.0);
    }
    ray_layers = kept.layers;
    let blocked = trace_any(position, kept.toward, kept.away * 0.9995);
    ray_layers = BAKE_EVERY;
    if blocked {
        return vec3f(0.0);
    }
    return kept.light * (total / weight / BAKE_PI);
}

fn bake_path(origin: vec3f, direction: vec3f, sharp: bool) -> BakeSeen {
    var out: BakeSeen;
    var share = vec3f(1.0);
    var start = origin;
    var way = direction;
    for (var bounce = 0u; bounce <= bake.bounces; bounce += 1u) {
        let hit = trace_ray(start, way, RAY_FAR);
        if !hit.found {
            out.light += share * bake_open_sky(way, select(2.0, 0.0, sharp && bounce == 0u));
            break;
        }
        if !hit.front && (materials[instances[hit.entity].material].flags & BAKE_DOUBLE) == 0u {
            if bounce == 0u {
                out.behind = 1.0;
            }
            break;
        }
        let found = hit_surface(hit, way);
        out.light += share * found.emissive;
        if found.unlit {
            out.light += share * found.color;
            break;
        }
        if bounce == bake.bounces {
            break;
        }
        let color = min(found.color, vec3f(0.95));
        let spot = ray_start(found.position, found.face_normal);
        out.light += share * color * bake_direct(spot, found.normal, false, instances[hit.entity].layers);
        share *= color;
        if bounce >= 2u {
            let chance = clamp(max(share.x, max(share.y, share.z)), 0.05, 0.95);
            if bake_random() > chance {
                break;
            }
            share /= chance;
        }
        way = bake_cosine(found.normal, vec2f(bake_random(), bake_random()));
        if dot(way, found.face_normal) <= 0.0 {
            way = reflect(way, found.face_normal);
        }
        start = spot;
    }
    let peak = max(out.light.x, max(out.light.y, out.light.z));
    out.light *= min(1.0, bake.brightest / max(peak, 0.000001));
    return out;
}

fn bake_shift(index: u32) -> vec2f {
    let a = bake_hash(index ^ bake.seed);
    return vec2f(vec2u(a, bake_hash(a)) >> vec2u(8u)) / 16777216.0;
}

@compute @workgroup_size(64)
fn bake_map(@builtin(global_invocation_id) id: vec3u) {
    ray_layers = BAKE_EVERY;
    if id.x >= bake.count {
        return;
    }
    let index = bake.first + id.x;
    let spot = bake_points[index];
    let normal = octahedral(unpack2x16snorm(spot.normal));
    let face = octahedral(unpack2x16snorm(spot.face));
    let origin = ray_start(spot.position, face);
    let across = bake_across(face);
    let shift = bake_shift(index);
    bake_state = bake_hash(index + bake_hash(bake.start + bake.seed));
    ray_luck = bake_random();
    var sum = vec3f(0.0);
    var straight = vec3f(0.0);
    var behind = 0.0;
    for (var s = 0u; s < bake.samples; s += 1u) {
        let part = bake_spread(bake.start + s, shift.yx) - 0.5;
        let off = across * vec3f(part * spot.size, 0.0);
        let far = length(off);
        let clear = far > 0.0 && !trace_any(origin, off / max(far, 0.000001), far);
        straight += bake_direct(origin + select(vec3f(0.0), off, clear), normal, true, spot.layers);
        var way = bake_cosine(normal, bake_spread(bake.start + s, shift));
        if dot(way, face) <= 0.0 {
            way = reflect(way, face);
        }
        let seen = bake_path(origin, way, false);
        sum += seen.light;
        behind += seen.behind;
    }
    bake_sums[index * 2u] += vec4f(sum, f32(bake.samples));
    bake_sums[index * 2u + 1u] += vec4f(behind, straight);
}

@compute @workgroup_size(64)
fn bake_volume(@builtin(global_invocation_id) id: vec3u) {
    ray_layers = BAKE_EVERY;
    if id.x >= bake.count {
        return;
    }
    let index = bake.first + id.x;
    let spot = bake_points[index];
    let shift = bake_shift(index);
    bake_state = bake_hash(index + bake_hash(bake.start + bake.seed));
    ray_luck = bake_random();
    var sides: array<vec3f, 6>;
    var behind = 0.0;
    for (var s = 0u; s < bake.samples; s += 1u) {
        let way = bake_ball(bake_spread(bake.start + s, shift));
        let world = turned(bake.box_turn, way);
        let seen = bake_path(spot.position, world, false);
        behind += seen.behind;
        for (var axis = 0u; axis < 3u; axis += 1u) {
            sides[axis * 2u] += seen.light * max(way[axis], 0.0) * 4.0;
            sides[axis * 2u + 1u] += seen.light * max(-way[axis], 0.0) * 4.0;
        }
    }
    for (var k = 0u; k < 6u; k += 1u) {
        bake_sums[index * 7u + k] += vec4f(sides[k], 0.0);
    }
    bake_sums[index * 7u + 6u] += vec4f(behind, f32(bake.samples), 0.0, 0.0);
}

@compute @workgroup_size(64)
fn bake_probe(@builtin(global_invocation_id) id: vec3u) {
    ray_layers = BAKE_EVERY;
    if id.x >= bake.count {
        return;
    }
    let index = bake.first + id.x;
    let spot = bake_points[index];
    let cell = vec2f(f32(spot.at & 0xffffu), f32(spot.at >> 16u));
    let size = vec2f(spot.size, spot.size * 0.5);
    let shift = bake_shift(index);
    bake_state = bake_hash(index + bake_hash(bake.start + bake.seed));
    ray_luck = bake_random();
    var sum = vec3f(0.0);
    for (var s = 0u; s < bake.samples; s += 1u) {
        let uv = (cell + bake_spread(bake.start + s, shift)) / size;
        sum += bake_path(spot.position, equirect_direction(uv), true).light;
    }
    bake_sums[index * 2u] += vec4f(sum, f32(bake.samples));
}
