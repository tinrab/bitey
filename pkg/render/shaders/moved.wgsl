#import bitey::effect

fn moved_by_camera(last_from_now: mat4x4f, jitter: vec2f, size: vec2f, at: vec2i, depth: f32) -> vec2f {
    let last = last_from_now * vec4f(effect_ndc((vec2f(at) + 0.5) / size), max(depth, 0.0000001), 1.0);
    let spot = last.xy / max(last.w, 0.000001);
    return (vec2f(at) + 0.5 - jitter) / size - vec2f(spot.x * 0.5 + 0.5, 0.5 - spot.y * 0.5);
}

fn moved_is_held(held: vec2f, depth: f32) -> bool {
    return depth > 0.0 && all(abs(held) < vec2f(4.0));
}
