#import bitey::rays::cache

@group(2) @binding(4) var<storage, read_write> held_rows: array<vec4u>;

struct Lamp {
    index: u32,
    seed: u32,
    weight: f32,
    count: f32,
}

struct Bounce {
    position: vec3f,
    normal: vec3f,
    light: vec3f,
    weight: f32,
    count: f32,
}

struct Kept {
    lamp: Lamp,
    bounce: Bounce,
    depth: f32,
    normal: vec3f,
}

fn packed_weight(weight: f32, count: f32) -> u32 {
    return ((bitcast<u32>(max(weight, 0.0)) << 1u) & 0xffffff00u) | u32(clamp(count, 0.0, 255.0));
}

fn weight_of(word: u32) -> f32 {
    return bitcast<f32>((word & 0xffffff00u) >> 1u);
}

fn count_of(word: u32) -> f32 {
    return f32(word & 255u);
}

fn packed_light(c: vec3f) -> u32 {
    let most = max(max(c.r, c.g), max(c.b, 1.0e-9));
    let power = clamp(ceil(log2(most)) + 15.0, 0.0, 31.0);
    let scale = exp2(power - 15.0) / 511.0;
    let v = vec3u(clamp(c / scale + 0.5, vec3f(0.0), vec3f(511.0)));
    return v.r | (v.g << 9u) | (v.b << 18u) | (u32(power) << 27u);
}

fn light_from(word: u32) -> vec3f {
    let scale = exp2(f32(word >> 27u) - 15.0) / 511.0;
    return vec3f(f32(word & 511u), f32((word >> 9u) & 511u), f32((word >> 18u) & 511u)) * scale;
}

fn held_place(pixel: vec2u, second: bool) -> u32 {
    let index = pixel.y * ray.size.x + pixel.x;
    return (index + select(0u, ray.size.x * ray.size.y, second)) * 3u;
}

fn keep(pixel: vec2u, second: bool, kept: Kept) {
    let at = held_place(pixel, second);
    held_rows[at] = vec4u(kept.lamp.index, kept.lamp.seed, packed_weight(kept.lamp.weight, kept.lamp.count), bitcast<u32>(kept.depth));
    held_rows[at + 1u] = vec4u(bitcast<vec3u>(kept.bounce.position), packed_light(kept.bounce.light * exp2(cache_power())));
    held_rows[at + 2u] = vec4u(octahedral_word(kept.bounce.normal), packed_weight(kept.bounce.weight, kept.bounce.count), octahedral_word(kept.normal), 0u);
}

fn held_at(pixel: vec2u, second: bool) -> Kept {
    let at = held_place(pixel, second);
    let a = held_rows[at];
    let b = held_rows[at + 1u];
    let c = held_rows[at + 2u];
    var out: Kept;
    out.lamp = Lamp(a.x, a.y, weight_of(a.z), count_of(a.z));
    out.depth = bitcast<f32>(a.w);
    out.bounce.position = bitcast<vec3f>(b.xyz);
    out.bounce.light = light_from(b.w) * exp2(-power_of(select(stored_before(), stored_exposure(), second)));
    out.bounce.normal = normal_from(c.x);
    out.bounce.weight = weight_of(c.y);
    out.bounce.count = count_of(c.y);
    out.normal = normal_from(c.z);
    return out;
}

fn inside_picture(at: vec2i) -> bool {
    return all(at >= vec2i(0)) && all(at < vec2i(ray.size));
}
