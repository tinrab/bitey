#import bitey::screen
#import bitey::effect

@group(0) @binding(1) var full_depth: texture_depth_2d;
@group(0) @binding(2) var full_source: texture_2d<f32>;

fn full_away(depth: f32) -> f32 {
    if (effect.flags & EFFECT_ORTHOGRAPHIC) != 0u {
        return max((effect.view_to_clip[3].z - depth) / effect.view_to_clip[2].z, 0.0001);
    }
    return effect.near / max(depth, 0.0000001);
}

@fragment
fn occlusion_full(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.position.xy);
    let depth = textureLoad(full_depth, at, 0);
    if depth <= 0.0 {
        return vec4f(1.0);
    }
    let small = vec2i(textureDimensions(full_source));
    let full = vec2i(textureDimensions(full_depth));
    let spot = (vec2f(at) + 0.5) * 0.5 - 0.5;
    let corner = vec2i(floor(spot));
    let part = fract(spot);
    let here = full_away(depth);
    var sum = 0.0;
    var total = 0.0;
    for (var i = 0; i < 4; i += 1) {
        let step = vec2i(i & 1, i >> 1u);
        let tap = clamp(corner + step, vec2i(0), small - 1);
        let there = full_away(textureLoad(full_depth, min(tap * 2, full - 1), 0));
        let level = select(1.0 - part, part, step == vec2i(1));
        let weight = (level.x * level.y + 0.01) / (0.001 + abs(here - there) / here);
        sum += textureLoad(full_source, tap, 0).r * weight;
        total += weight;
    }
    let open = mix(1.0, sum / total, clamp(effect.occlusion, 0.0, 1.0));
    return vec4f(pow(open, max(effect.occlusion, 1.0)));
}
