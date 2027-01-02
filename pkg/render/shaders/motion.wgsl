#import bitey::screen
#import bitey::effect
#import bitey::motion_row

@group(0) @binding(1) var<uniform> motion: MotionRow;
@group(0) @binding(2) var motion_depth: texture_depth_2d;
@group(0) @binding(3) var motion_first: texture_2d<f32>;
@group(0) @binding(4) var motion_second: texture_2d<f32>;
@group(0) @binding(5) var motion_third: texture_2d<f32>;
@group(0) @binding(6) var motion_sampler: sampler;

const MOTION_TILE: i32 = 32;

fn motion_depth_at(pixel: vec2i) -> f32 {
    return textureLoad(motion_depth, effect_source(pixel, textureDimensions(motion_depth)), 0);
}

fn camera_moved(in: ScreenOut) -> vec4f {
    let depth = motion_depth_at(vec2i(in.position.xy));
    let point = effect_ndc(in.uv);
    let last = motion.last_from_now * vec4f(point, depth, 1.0);
    return vec4f(motion_pixels(vec3f(point, 1.0), last.xyw, effect.size, motion.shutter, motion.most), 0.0, 0.0);
}

@fragment
fn motion_camera(in: ScreenOut) -> @location(0) vec4f {
    return camera_moved(in);
}

@fragment
fn motion_scene(in: ScreenOut) -> @location(0) vec4f {
    let held = textureLoad(motion_first, effect_source(vec2i(in.position.xy), textureDimensions(motion_first)), 0).xy;
    if any(abs(held) >= vec2f(4.0)) {
        return camera_moved(in);
    }
    let moved = held * effect.size * motion.shutter;
    let length = length(moved);
    return vec4f(moved * min(1.0, motion.most / max(length, 0.0001)), 0.0, 0.0);
}

@fragment
fn motion_tile(in: ScreenOut) -> @location(0) vec4f {
    let last = vec2i(textureDimensions(motion_first)) - 1;
    let corner = vec2i(in.position.xy) * MOTION_TILE;
    var best = vec2f(0.0);
    for (var y = 0; y < MOTION_TILE; y += 2) {
        for (var x = 0; x < MOTION_TILE; x += 2) {
            let one = textureLoad(motion_first, min(corner + vec2i(x, y), last), 0).xy;
            if dot(one, one) > dot(best, best) {
                best = one;
            }
        }
    }
    return vec4f(best, 0.0, 0.0);
}

@fragment
fn motion_wide(in: ScreenOut) -> @location(0) vec4f {
    let last = vec2i(textureDimensions(motion_first)) - 1;
    let here = vec2i(in.position.xy);
    var best = vec2f(0.0);
    for (var y = -motion.tiles; y <= motion.tiles; y += 1) {
        for (var x = -motion.tiles; x <= motion.tiles; x += 1) {
            let at = here + vec2i(x, y);
            if any(at < vec2i(0)) || any(at > last) {
                continue;
            }
            let one = textureLoad(motion_first, at, 0).xy;
            let gap = vec2f(max(abs(vec2i(x, y)) - 1, vec2i(0)) * MOTION_TILE);
            if dot(one, one) > dot(best, best) && all(gap <= abs(one) * 0.5 + 1.0) {
                best = one;
            }
        }
    }
    return vec4f(best, 0.0, 0.0);
}

fn motion_away(pixel: vec2i) -> f32 {
    let depth = motion_depth_at(pixel);
    let lens = effect.view_to_clip;
    if (effect.flags & EFFECT_ORTHOGRAPHIC) != 0u {
        return max((lens[3].z - depth) / lens[2].z, 0.0001);
    }
    return effect.near / max(depth, 0.0000001);
}

fn motion_before(a: f32, b: f32) -> f32 {
    return saturate(1.0 - (a - b) / (min(a, b) * 0.04));
}

fn motion_reach(length: f32, gap: f32) -> f32 {
    return 1.0 - smoothstep(length * 0.95, length * 1.05, gap);
}

@fragment
fn motion_blur(in: ScreenOut) -> @location(0) vec4f {
    let pixel = vec2i(in.position.xy);
    let here = textureLoad(motion_first, pixel, 0);
    let widest = textureLoad(motion_third, pixel / MOTION_TILE, 0).xy * 0.5;
    if dot(widest, widest) < 0.0625 {
        return here;
    }
    let last = vec2i(effect.size) - 1;
    let own = max(length(textureLoad(motion_second, pixel, 0).xy) * 0.5, 0.5);
    let away = motion_away(pixel);
    let shift = pixel_noise(in.position.xy);
    let count = f32(motion.samples);
    let color = effect_finite(here.rgb);
    var sum = vec3f(0.0);
    for (var i = 0u; i < motion.samples; i += 1u) {
        let spot = widest * ((f32(i) + shift) / count * 2.0 - 1.0);
        let at = pixel + vec2i(round(spot));
        if any(at < vec2i(0)) || any(at > last) {
            sum += color;
            continue;
        }
        let gap = length(spot);
        let there = max(length(textureLoad(motion_second, at, 0).xy) * 0.5, 0.5);
        let depth = motion_away(at);
        let front = motion_before(depth, away) * motion_reach(there, gap);
        let back = motion_before(away, depth) * motion_reach(own, gap);
        sum += mix(color, effect_finite(textureLoad(motion_first, at, 0).rgb), max(front, back));
    }
    return vec4f(sum / count, here.a);
}
