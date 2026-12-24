#import bitey::core
#import bitey::light_rows
#import bitey::noise

@group(1) @binding(2) var<storage, read> flat_reach: array<f32>;

const FLAT_POINT: u32 = 0u;
const FLAT_SPOT: u32 = 1u;
const FLAT_WHOLE: u32 = 2u;
const FLAT_ENTRIES: u32 = 1024u;
const FLAT_TAU: f32 = 6.2831853;

fn flat_word(at: u32) -> u32 {
    return light_words[light_params.places.w + (at >> 2u)][at & 3u];
}

fn flat_light_float(at: u32) -> f32 {
    return bitcast<f32>(flat_word(at));
}

fn flat_light_three(at: u32) -> vec3f {
    return vec3f(flat_light_float(at), flat_light_float(at + 1u), flat_light_float(at + 2u));
}

fn flat_entry(row: u32, place: f32, around: bool) -> f32 {
    let index = i32(floor(place));
    let count = i32(FLAT_ENTRIES);
    let held = select(clamp(index, 0, count - 1), ((index % count) + count) % count, around);
    return flat_reach[row * FLAT_ENTRIES + u32(held)];
}

fn flat_open(row: u32, place: f32, around: bool, away: f32) -> f32 {
    let low = place - 0.5;
    let share = fract(low);
    let first = select(0.0, 1.0, away <= flat_entry(row, low, around));
    let second = select(0.0, 1.0, away <= flat_entry(row, low + 1.0, around));
    return mix(first, second, share);
}

fn flat_shadow(row: u32, place: f32, around: bool, away: f32, soft: f32, texel: f32, pixel: vec2f) -> f32 {
    if soft <= 0.0 {
        return select(0.0, 1.0, away <= flat_entry(row, place, around));
    }
    let widest = f32(FLAT_ENTRIES) / 8.0;
    let search = clamp(soft / texel, 1.0, widest);
    var sum = 0.0;
    var found = 0.0;
    for (var i = 0u; i < 9u; i += 1u) {
        let entry = flat_entry(row, place + (f32(i) / 4.0 - 1.0) * search, around);
        if entry < away {
            sum += entry;
            found += 1.0;
        }
    }
    if found == 0.0 {
        return 1.0;
    }
    let near = sum / found;
    var wide = soft * (away - near) / max(near, 0.0001);
    if !around {
        wide = soft * (away - near) * 0.02;
    }
    let reach = clamp(wide / texel, 0.5, widest);
    let shift = pixel_noise(floor(pixel)) - 0.5;
    var open = 0.0;
    for (var i = 0u; i < 12u; i += 1u) {
        open += flat_open(row, place + ((f32(i) + 0.5 + shift) / 6.0 - 1.0) * reach, around, away);
    }
    return open / 12.0;
}

fn flat_response(normal: vec3f, to_light: vec3f) -> f32 {
    if normal.z <= -1.5 {
        return 1.0;
    }
    return max(dot(normal, normalize(to_light)), 0.0);
}

fn flat_light_at(row: u32, p: vec2f, pixel: vec2f, normal: vec3f) -> vec3f {
    let at = vec2f(flat_light_float(row), flat_light_float(row + 1u));
    let along = vec2f(flat_light_float(row + 2u), flat_light_float(row + 3u));
    let color = flat_light_three(row + 4u);
    let kind = flat_word(row + 7u);
    let radius = flat_light_float(row + 8u);
    let from_light = p - at;
    let shadow = flat_word(row + 15u);
    let soft = flat_light_float(row + 16u);
    let slot = flat_word(row + 17u);
    let side = vec2f(along.y, -along.x);
    var strength = 1.0;
    var to_light: vec3f;
    if kind == FLAT_WHOLE {
        to_light = vec3f(-along * flat_light_float(row + 14u), 1.0);
        if shadow != 0u {
            let depth = dot(from_light, along) + 3.0 * radius;
            let texel = 2.0 * radius / f32(FLAT_ENTRIES);
            let place = (dot(from_light, side) / (2.0 * radius) + 0.5) * f32(FLAT_ENTRIES);
            strength *= flat_shadow(shadow - 1u, place, false, depth, soft, texel, pixel);
        }
    } else {
        let away = length(from_light);
        if away >= radius {
            return vec3f(0.0);
        }
        let core = flat_light_float(row + 9u);
        let t = saturate((away - core) / max(radius - core, 0.0001));
        strength = pow(1.0 - t * t, flat_light_float(row + 10u));
        to_light = vec3f(-from_light, max(flat_light_float(row + 13u), 0.0001));
        if kind == FLAT_SPOT {
            let cone = saturate(dot(from_light, along) / max(away, 0.0001) * flat_light_float(row + 11u) + flat_light_float(row + 12u));
            strength *= cone * cone * (3.0 - 2.0 * cone);
        }
        if strength > 0.0 && shadow != 0u {
            let place = (atan2(from_light.y, from_light.x) / FLAT_TAU + 0.5) * f32(FLAT_ENTRIES);
            let texel = max(away, 0.0001) * FLAT_TAU / f32(FLAT_ENTRIES);
            strength *= flat_shadow(shadow - 1u, place, true, away, soft, texel, pixel);
        }
    }
    if strength <= 0.0 {
        return vec3f(0.0);
    }
    var shown = color * strength * flat_response(normal, to_light);
    if slot != 0u {
        let uv = vec2f(dot(from_light, side), -dot(from_light, along)) / (2.0 * radius) + 0.5;
        let picture = texture_color_at(slot, uv, 0.0);
        shown *= picture.rgb * picture.a;
    }
    return shown;
}

const FLAT_PLAIN: vec3f = vec3f(0.0, 0.0, -2.0);

fn flat_light(head: u32, p: vec2f, pixel: vec2f, normal: vec3f, layers: u32) -> vec3f {
    if head == 0u {
        return vec3f(1.0);
    }
    var total = flat_light_three(head);
    let cell = vec2u(clamp(pixel * view.texel * vec2f(16.0, 9.0), vec2f(0.0), vec2f(15.0, 8.0)));
    let entry = flat_word(head + 3u) + (cell.y * 16u + cell.x) * 2u;
    let first = flat_word(entry);
    let count = flat_word(entry + 1u);
    for (var i = 0u; i < count; i += 1u) {
        let row = flat_word(first + i);
        if (flat_word(row + 18u) & layers) == 0u {
            continue;
        }
        total += flat_light_at(row, p, pixel, normal);
    }
    return total;
}
