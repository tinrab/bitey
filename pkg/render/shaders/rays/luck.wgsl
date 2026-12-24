#import bitey::noise

var<private> luck: u32;

fn luck_begin(pixel: vec2u, frame: u32, salt: u32) {
    luck = mixed_bits(pixel.x + mixed_bits(pixel.y + mixed_bits(frame * 8u + salt)));
}

fn luck_word() -> u32 {
    luck = luck * 747796405u + 2891336453u;
    let word = ((luck >> ((luck >> 28u) + 4u)) ^ luck) * 277803737u;
    return (word >> 22u) ^ word;
}

fn luck_next() -> f32 {
    return f32(luck_word() >> 8u) * 0.000000059604645;
}

fn luck_pair() -> vec2f {
    let a = luck_next();
    return vec2f(a, luck_next());
}

fn seed_pair(seed: u32) -> vec2f {
    let a = mixed_bits(seed);
    let b = mixed_bits(a);
    return vec2f(f32(a >> 8u), f32(b >> 8u)) * 0.000000059604645;
}

fn axes_of(n: vec3f) -> mat3x3f {
    let side = select(-1.0, 1.0, n.z >= 0.0);
    let a = -1.0 / (side + n.z);
    let b = n.x * n.y * a;
    return mat3x3f(vec3f(1.0 + side * n.x * n.x * a, side * b, -side * n.x), vec3f(b, side + n.y * n.y * a, -n.y), n);
}

fn around_normal(n: vec3f, pair: vec2f) -> vec3f {
    let r = sqrt(pair.x);
    let turn = pair.y * 6.28318530717959;
    return normalize(axes_of(n) * vec3f(r * cos(turn), r * sin(turn), sqrt(max(0.0, 1.0 - pair.x))));
}

fn around_cone(axis: vec3f, size: f32, pair: vec2f) -> vec3f {
    let r = sqrt(pair.x) * size;
    let turn = pair.y * 6.28318530717959;
    return normalize(axes_of(axis) * vec3f(r * cos(turn), r * sin(turn), 1.0));
}

fn luminance_of(c: vec3f) -> f32 {
    return dot(c, vec3f(0.2126, 0.7152, 0.0722));
}
