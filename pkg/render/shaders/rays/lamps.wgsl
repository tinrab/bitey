#import bitey::rays::trace
#import bitey::rays::luck
#import bitey::equirect
#import bitey::falloff

const LAMP_SUN: u32 = 1u;
const LAMP_POINT: u32 = 2u;
const LAMP_SPOT: u32 = 3u;
const LAMP_RECT: u32 = 4u;
const LAMP_GLOW: u32 = 5u;
const LAMP_NONE: u32 = 0xffffffffu;
const LAMP_ROWS: u32 = 8u;
const LAMP_EVERY: u32 = 0xffffffffu;

var<private> lamp_layers: u32 = 0u;

struct LampSeen {
    toward: vec3f,
    reach: f32,
    light: vec3f,
    share: f32,
    glow: bool,
    facing: f32,
    layers: u32,
}

fn lamp_count() -> u32 {
    return select(0u, ray_rows[0].w, ray_rows[1].x > 0u);
}

fn lamp_pick(chance: f32, other: f32) -> u32 {
    let count = ray_rows[0].w;
    let k = min(u32(chance * f32(count)), count - 1u);
    let row = ray_rows[ray_rows[0].z + k * LAMP_ROWS + 6u];
    return select(row.z, k, other < bitcast<f32>(row.y));
}

fn lamp_chance(index: u32) -> f32 {
    return bitcast<f32>(ray_rows[ray_rows[0].z + index * LAMP_ROWS + 6u].x);
}

fn lamp_glow(at: u32, seed: u32, position: vec3f) -> LampSeen {
    var out: LampSeen;
    let color = bitcast<vec4f>(ray_rows[at + 1u]).rgb;
    let mesh = ray_rows[at + 3u];
    let instance = instances[mesh.x];
    if (instance.layers & view.layers) == 0u {
        out.share = 1.0;
        return out;
    }
    let pick = mixed_bits(seed ^ 0x5bd1e995u) % max(mesh.y, 1u);
    let corners = ray_rows[mesh.z + pick].xyz + mesh.w;
    var uv = seed_pair(seed);
    if uv.x + uv.y > 1.0 {
        uv = vec2f(1.0) - uv;
    }
    let a = instance_point(instance, read_position(corners.x));
    let b = instance_point(instance, read_position(corners.y));
    let c = instance_point(instance, read_position(corners.z));
    let across = cross(b - a, c - a);
    let twice = length(across);
    let row = materials[instance.material];
    let target_point = a + (b - a) * uv.x + (c - a) * uv.y;
    let gap = target_point - position;
    let squared = max(dot(gap, gap), 0.000001);
    out.reach = sqrt(squared);
    out.toward = gap / out.reach;
    out.glow = true;
    out.share = 2.0 / max(twice * f32(mesh.y), 1.0e-12);
    var facing = -dot(across, out.toward) / max(twice, 1.0e-12) * instance_side(instance);
    if (row.flags & 4u) != 0u {
        facing = abs(facing);
    }
    if facing <= 0.0 || twice <= 0.0 {
        return out;
    }
    let picture = texture_color_at(row.emissive_slot, ray_uv(mesh.x, corners, uv, RAY_EMISSIVE_UV2), 1.0).rgb;
    out.facing = facing;
    out.light = color * picture * facing / squared;
    return out;
}

fn lamp_picture(at: u32, kind: u32, along: vec3f, offset: vec3f) -> vec3f {
    let more = ray_rows[at + 3u];
    if more.z == 0u {
        return vec3f(1.0);
    }
    let right = bitcast<vec4f>(ray_rows[at + 4u]);
    let up = bitcast<vec4f>(ray_rows[at + 5u]);
    let across = vec2f(dot(offset, right.xyz), -dot(offset, up.xyz));
    var uv = vec2f(0.5);
    if kind == LAMP_SUN {
        uv = across / (2.0 * vec2f(right.w, up.w)) + 0.5;
    } else if kind == LAMP_POINT {
        let d = offset / max(length(offset), 0.000001);
        uv = equirect_uv(vec3f(dot(d, right.xyz), dot(d, up.xyz), -dot(d, along)));
        uv.y = clamp(uv.y, 0.002, 0.998);
    } else {
        let ahead = max(dot(offset, along), 0.000001);
        uv = clamp(across * bitcast<f32>(more.w) / ahead * 0.5 + 0.5, vec2f(0.002), vec2f(0.998));
    }
    return texture_color_at(more.z, uv, 0.0).rgb;
}

fn lamp_seen(index: u32, seed: u32, position: vec3f) -> LampSeen {
    let at = ray_rows[0].z + index * LAMP_ROWS;
    let first = ray_rows[at];
    var out: LampSeen;
    out.share = 1.0;
    if index >= ray_rows[0].w || first.w == 0u {
        return out;
    }
    let layers = ray_rows[at + 6u].w;
    if layers != LAMP_EVERY && (layers & lamp_layers) == 0u {
        return out;
    }
    out.layers = select(layers, 0u, layers == LAMP_EVERY);
    if first.w == LAMP_GLOW {
        return lamp_glow(at, seed, position);
    }
    let place = bitcast<vec3f>(first.xyz);
    let color = bitcast<vec4f>(ray_rows[at + 1u]);
    let along = bitcast<vec4f>(ray_rows[at + 2u]);
    let more = bitcast<vec4f>(ray_rows[at + 3u]);
    let pair = seed_pair(seed);
    if first.w == LAMP_SUN {
        out.toward = around_cone(-along.xyz, along.w, pair);
        out.reach = RAY_FAR;
        out.light = color.rgb * lamp_picture(at, first.w, along.xyz, position - place);
        return out;
    }
    if first.w == LAMP_RECT {
        let right = bitcast<vec3f>(ray_rows[at + 4u].xyz);
        let up = bitcast<vec3f>(ray_rows[at + 5u].xyz);
        let target_point = place + right * (pair.x * 2.0 - 1.0) + up * (pair.y * 2.0 - 1.0);
        let gap = target_point - position;
        let squared = max(dot(gap, gap), 0.000001);
        out.reach = sqrt(squared);
        out.toward = gap / out.reach;
        out.share = 1.0 / max(4.0 * length(right) * length(up), 1.0e-9);
        let window = saturate(1.0 - pow(squared / max(color.a * color.a, 0.000001), 2.0));
        out.light = color.rgb * max(-dot(along.xyz, out.toward), 0.0) / squared * window * window;
        let slot = ray_rows[at + 3u].z;
        if slot != 0u {
            out.light *= texture_color_at(slot, clamp(vec2f(1.0) - pair, vec2f(0.002), vec2f(0.998)), 0.0).rgb;
        }
        return out;
    }
    let middle = place - position;
    let squared = dot(middle, middle);
    let straight = middle / max(sqrt(squared), 0.0001);
    var strength = light_falloff(squared, color.a);
    if first.w == LAMP_SPOT {
        let cone = saturate(-dot(along.xyz, straight) * more.x + more.y);
        strength *= cone * cone;
    }
    let gap = middle + axes_of(straight) * vec3f(around_disk(pair) * along.w, 0.0);
    out.reach = length(gap);
    out.toward = gap / max(out.reach, 0.0001);
    out.light = color.rgb * strength;
    if strength > 0.0 {
        out.light *= lamp_picture(at, first.w, along.xyz, -middle);
    }
    return out;
}

fn around_disk(pair: vec2f) -> vec2f {
    let r = sqrt(pair.x);
    return r * vec2f(cos(pair.y * 6.28318530717959), sin(pair.y * 6.28318530717959));
}

fn lamp_open(position: vec3f, normal: vec3f, seen: LampSeen) -> bool {
    ray_layers = seen.layers;
    let blocked = trace_any(ray_start(position, normal), seen.toward, select(seen.reach * 0.999 - 0.0005, RAY_FAR, seen.reach >= RAY_FAR));
    ray_layers = 0u;
    return !blocked;
}

fn lamp_clear(position: vec3f, normal: vec3f, seen: LampSeen) -> vec3f {
    ray_tints = true;
    ray_tint = vec3f(1.0);
    let open = lamp_open(position, normal, seen);
    ray_tints = false;
    return select(vec3f(0.0), ray_tint, open);
}

var<private> lamps_that_glow: bool = false;

fn direct_at(position: vec3f, normal: vec3f, tries: u32, entity: u32) -> vec3f {
    if lamp_count() == 0u {
        return vec3f(0.0);
    }
    lamp_layers = instances[entity].layers;
    var sum = 0.0;
    var best: LampSeen;
    var goal = 0.0;
    for (var k = 0u; k < tries; k += 1u) {
        let index = lamp_pick(luck_next(), luck_next());
        let seen = lamp_seen(index, luck_word(), position);
        let value = select(luminance_of(seen.light) * max(dot(normal, seen.toward), 0.0), 0.0, lamps_that_glow && !seen.glow);
        let weight = value / max(lamp_chance(index) * seen.share, 1.0e-12);
        sum += weight;
        if weight > 0.0 && luck_next() * sum < weight {
            best = seen;
            goal = value;
        }
    }
    lamp_layers = 0u;
    if goal <= 0.0 {
        return vec3f(0.0);
    }
    return lamp_clear(position, normal, best) * best.light * max(dot(normal, best.toward), 0.0) * (sum / (goal * f32(tries))) * 0.318309886;
}
