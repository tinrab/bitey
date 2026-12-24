#import bitey::core

@group(3) @binding(0) var<storage, read> sprite_words: array<u32>;

fn flat_float(at: u32) -> f32 {
    return bitcast<f32>(sprite_words[at]);
}

fn flat_pair(at: u32) -> vec2f {
    return vec2f(flat_float(at), flat_float(at + 1u));
}

fn flat_three(at: u32) -> vec3f {
    return vec3f(flat_float(at), flat_float(at + 1u), flat_float(at + 2u));
}

fn flat_four(at: u32) -> vec4f {
    return vec4f(flat_pair(at), flat_pair(at + 2u));
}

const CLIP_OVAL: u32 = 1u;
const CLIP_OUTSIDE: u32 = 2u;

fn clip_one(at: u32, p: vec2f, pixel: f32) -> f32 {
    let x = flat_three(at);
    let y = flat_three(at + 3u);
    let local = vec2f(dot(x, vec3f(p, 1.0)), dot(y, vec3f(p, 1.0)));
    let half = flat_pair(at + 6u);
    let radius = min(flat_float(at + 8u), min(half.x, half.y));
    let flags = sprite_words[at + 10u];
    let scale = max(length(vec2f(x.x, y.x)), 0.000001);
    var away: f32;
    if (flags & CLIP_OVAL) != 0u {
        let ratio = local / max(half, vec2f(0.000001));
        let size = length(ratio);
        away = (size - 1.0) * size / max(length(ratio / max(half, vec2f(0.000001))), 0.000001);
    } else {
        let corner = abs(local) - half + radius;
        away = length(max(corner, vec2f(0.0))) + min(max(corner.x, corner.y), 0.0) - radius;
    }
    var share = saturate(0.5 - away / max(flat_float(at + 9u), pixel * scale));
    let sweep = flat_float(at + 11u);
    if sweep < 1.0 {
        let turn = fract(atan2(local.x, local.y) / 6.2831853 + 1.0);
        share *= select(0.0, 1.0, turn < sweep);
    }
    return select(share, 1.0 - share, (flags & CLIP_OUTSIDE) != 0u);
}

fn clip_share(first: u32, p: vec2f, pixel: f32) -> f32 {
    var share = 1.0;
    var at = first;
    for (var step = 0u; step < 8u && at != 0u; step += 1u) {
        share *= clip_one(at, p, pixel);
        at = sprite_words[at + 12u];
    }
    return share;
}
