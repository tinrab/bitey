#import bitey::screen
#import bitey::effect

@group(0) @binding(1) var bloom_source: texture_2d<f32>;
@group(0) @binding(2) var bloom_sampler: sampler;
#if FIRST
@group(0) @binding(3) var<storage, read> bloom_exposure: vec4f;
#endif

fn bloom_tap(uv: vec2f, x: f32, y: f32) -> vec3f {
    let texel = 1.0 / vec2f(textureDimensions(bloom_source));
    return effect_finite(textureSampleLevel(bloom_source, bloom_sampler, uv + vec2f(x, y) * texel * effect.bloom_stretch, 0.0).rgb);
}

fn bloom_light(uv: vec2f, x: f32, y: f32) -> vec3f {
    let texel = 1.0 / vec2f(textureDimensions(bloom_source));
    return effect_light(textureSampleLevel(bloom_source, bloom_sampler, uv + vec2f(x, y) * texel * effect.bloom_stretch, 0.0).rgb);
}

fn bloom_calm(color: vec3f) -> vec4f {
    let weight = 1.0 / (1.0 + effect_luminance(color));
    return vec4f(color * weight, weight);
}

fn bloom_bright(color: vec3f) -> vec3f {
    let limit = effect.bloom_threshold;
    if (limit <= 0.0) {
        return color;
    }
    let peak = max(max(color.r, color.g), color.b);
    let knee = limit * clamp(effect.bloom_knee, 0.0, 1.0);
    let soft = clamp(peak - limit + knee, 0.0, 2.0 * knee);
    let kept = max(soft * soft / (4.0 * knee + 0.0001), peak - limit);
    return color * (kept / max(peak, 0.0001));
}

#if FIRST
@fragment
fn bloom_first(in: ScreenOut) -> @location(0) vec4f {
    let middle = bloom_light(in.uv, 0.0, 0.0);
    let up = bloom_light(in.uv, 0.0, -2.0);
    let down = bloom_light(in.uv, 0.0, 2.0);
    let left = bloom_light(in.uv, -2.0, 0.0);
    let right = bloom_light(in.uv, 2.0, 0.0);
    let inner = (bloom_light(in.uv, -1.0, -1.0) + bloom_light(in.uv, 1.0, -1.0) + bloom_light(in.uv, -1.0, 1.0) + bloom_light(in.uv, 1.0, 1.0)) * 0.25;
    let a = (bloom_light(in.uv, -2.0, -2.0) + up + left + middle) * 0.25;
    let b = (bloom_light(in.uv, 2.0, -2.0) + up + right + middle) * 0.25;
    let c = (bloom_light(in.uv, -2.0, 2.0) + down + left + middle) * 0.25;
    let d = (bloom_light(in.uv, 2.0, 2.0) + down + right + middle) * 0.25;
    let scale = effect.exposure * bloom_exposure.x / effect_stored();
    let sum = bloom_calm(inner * scale) * 0.5 + (bloom_calm(a * scale) + bloom_calm(b * scale) + bloom_calm(c * scale) + bloom_calm(d * scale)) * 0.125;
    return vec4f(bloom_bright(sum.rgb / max(sum.a, 0.0001)), 1.0);
}
#endif

@fragment
fn bloom_down(in: ScreenOut) -> @location(0) vec4f {
    var color = bloom_tap(in.uv, 0.0, 0.0) * 0.125;
    color += (bloom_tap(in.uv, -1.0, -1.0) + bloom_tap(in.uv, 1.0, -1.0) + bloom_tap(in.uv, -1.0, 1.0) + bloom_tap(in.uv, 1.0, 1.0)) * 0.125;
    color += (bloom_tap(in.uv, 0.0, -2.0) + bloom_tap(in.uv, 0.0, 2.0) + bloom_tap(in.uv, -2.0, 0.0) + bloom_tap(in.uv, 2.0, 0.0)) * 0.0625;
    color += (bloom_tap(in.uv, -2.0, -2.0) + bloom_tap(in.uv, 2.0, -2.0) + bloom_tap(in.uv, -2.0, 2.0) + bloom_tap(in.uv, 2.0, 2.0)) * 0.03125;
    return vec4f(color, 1.0);
}

@fragment
fn bloom_up(in: ScreenOut) -> @location(0) vec4f {
    var color = bloom_tap(in.uv, 0.0, 0.0) * 4.0;
    color += (bloom_tap(in.uv, 0.0, -1.0) + bloom_tap(in.uv, 0.0, 1.0) + bloom_tap(in.uv, -1.0, 0.0) + bloom_tap(in.uv, 1.0, 0.0)) * 2.0;
    color += bloom_tap(in.uv, -1.0, -1.0) + bloom_tap(in.uv, 1.0, -1.0) + bloom_tap(in.uv, -1.0, 1.0) + bloom_tap(in.uv, 1.0, 1.0);
    return vec4f(color / 16.0, effect.bloom_spread);
}

@fragment
fn bloom_backdrop(in: ScreenOut) -> @location(0) vec4f {
    return vec4f(effect.backdrop.rgb * effect_stored(), effect.backdrop.a);
}

@fragment
fn bloom_copy(in: ScreenOut) -> @location(0) vec4f {
    return vec4f(effect_light(textureSampleLevel(bloom_source, bloom_sampler, in.uv, 0.0).rgb), 1.0);
}

@fragment
fn bloom_take(in: ScreenOut) -> @location(0) vec4f {
    return vec4f(effect_painted(textureSampleLevel(bloom_source, bloom_sampler, in.uv, 0.0).rgb) * effect_stored(), 1.0);
}
