#import bitey::screen
#import bitey::effect
#import bitey::output

@group(0) @binding(1) var fxaa_source: texture_2d<f32>;
@group(0) @binding(2) var fxaa_sampler: sampler;

#if LOW
const FXAA_LEAST: f32 = 0.0833;
const FXAA_SHARE: f32 = 0.25;
const FXAA_COUNT: u32 = 5u;
const FXAA_STRIDES = array<f32, 5>(1.0, 1.5, 2.0, 4.0, 12.0);
#endif
#if MEDIUM
const FXAA_LEAST: f32 = 0.0625;
const FXAA_SHARE: f32 = 0.166;
const FXAA_COUNT: u32 = 8u;
const FXAA_STRIDES = array<f32, 8>(1.0, 1.0, 1.5, 2.0, 2.0, 2.0, 4.0, 8.0);
#endif
#if HIGH
const FXAA_LEAST: f32 = 0.0312;
const FXAA_SHARE: f32 = 0.125;
const FXAA_COUNT: u32 = 10u;
const FXAA_STRIDES = array<f32, 10>(1.0, 1.0, 1.0, 1.0, 1.5, 2.0, 2.0, 2.0, 4.0, 8.0);
#endif
#if ULTRA
const FXAA_LEAST: f32 = 0.0156;
const FXAA_SHARE: f32 = 0.063;
const FXAA_COUNT: u32 = 14u;
const FXAA_STRIDES = array<f32, 14>(1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.5, 2.0, 2.0, 2.0, 2.0, 4.0, 8.0, 8.0);
#endif

#if BEHIND
fn fxaa_bright(color: vec3f) -> f32 {
    let light = max(effect_luminance(effect_light(color)), 0.0);
    return sqrt(light / (1.0 + light));
}

fn fxaa_shown(color: vec3f) -> vec3f {
    return effect_light(color);
}
#else
fn fxaa_bright(color: vec3f) -> f32 {
    return sqrt(effect_luminance(color));
}

fn fxaa_shown(color: vec3f) -> vec3f {
    return output_color(color);
}
#endif

fn fxaa_luma(uv: vec2f) -> f32 {
    return fxaa_bright(textureSampleLevel(fxaa_source, fxaa_sampler, uv, 0.0).rgb);
}

@fragment
fn fxaa_fragment(in: ScreenOut) -> @location(0) vec4f {
    let texel = effect.texel;
    let color = textureSampleLevel(fxaa_source, fxaa_sampler, in.uv, 0.0);
    let middle = fxaa_bright(color.rgb);
    let up = fxaa_luma(in.uv + vec2f(0.0, -texel.y));
    let down = fxaa_luma(in.uv + vec2f(0.0, texel.y));
    let left = fxaa_luma(in.uv + vec2f(-texel.x, 0.0));
    let right = fxaa_luma(in.uv + vec2f(texel.x, 0.0));
    let brightest = max(middle, max(max(up, down), max(left, right)));
    let darkest = min(middle, min(min(up, down), min(left, right)));
    let contrast = brightest - darkest;
    if (contrast < max(FXAA_LEAST, brightest * FXAA_SHARE)) {
        return vec4f(fxaa_shown(color.rgb), color.a);
    }

    let up_left = fxaa_luma(in.uv + vec2f(-texel.x, -texel.y));
    let up_right = fxaa_luma(in.uv + vec2f(texel.x, -texel.y));
    let down_left = fxaa_luma(in.uv + vec2f(-texel.x, texel.y));
    let down_right = fxaa_luma(in.uv + vec2f(texel.x, texel.y));
    let across = abs(up_left + down_left - 2.0 * left) + 2.0 * abs(up + down - 2.0 * middle) + abs(up_right + down_right - 2.0 * right);
    let along = abs(up_left + up_right - 2.0 * up) + 2.0 * abs(left + right - 2.0 * middle) + abs(down_left + down_right - 2.0 * down);
    let horizontal = across >= along;

    let first = select(left, up, horizontal);
    let second = select(right, down, horizontal);
    let first_step = abs(first - middle);
    let second_step = abs(second - middle);
    let use_first = first_step >= second_step;
    let steepest = max(first_step, second_step);
    let average = 0.5 * (middle + select(second, first, use_first));
    let side = select(1.0, -1.0, use_first);
    let normal = select(vec2f(texel.x, 0.0), vec2f(0.0, texel.y), horizontal) * side;
    let walk = select(vec2f(0.0, texel.y), vec2f(texel.x, 0.0), horizontal);
    let start = in.uv + normal * 0.5;

    let limit = steepest * 0.25;
    var back = 0.0;
    var front = 0.0;
    var back_end = 0.0;
    var front_end = 0.0;
    var back_done = false;
    var front_done = false;
    for (var i = 0u; i < FXAA_COUNT; i++) {
        let stride = FXAA_STRIDES[i];
        if (!back_done) {
            back += stride;
            back_end = fxaa_luma(start - walk * back) - average;
            back_done = abs(back_end) >= limit;
        }
        if (!front_done) {
            front += stride;
            front_end = fxaa_luma(start + walk * front) - average;
            front_done = abs(front_end) >= limit;
        }
        if (back_done && front_done) {
            break;
        }
    }

    let nearest_end = select(front_end, back_end, back < front);
    let turned = (back_end < 0.0) != (front_end < 0.0) || !back_done || !front_done;
    let toward = turned && (nearest_end < 0.0) != (middle < average);
    let edge = select(0.0, 0.5 - min(back, front) / (back + front), toward);

    let around = (2.0 * (up + down + left + right) + up_left + up_right + down_left + down_right) / 12.0;
    let soft = smoothstep(0.0, 1.0, clamp(abs(around - middle) / contrast, 0.0, 1.0));
    let offset = max(edge, select(0.0, soft * soft * 0.75, turned));
    return vec4f(fxaa_shown(textureSampleLevel(fxaa_source, fxaa_sampler, in.uv + normal * offset, 0.0).rgb), color.a);
}
