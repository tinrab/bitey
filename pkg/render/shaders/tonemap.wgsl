#import bitey::screen
#import bitey::effect
#import bitey::output
#import bitey::curves
#if GRADE
#import bitey::grading
#endif
#if LENS
#import bitey::lens
#endif

@group(0) @binding(1) var tonemap_source: texture_2d<f32>;
@group(0) @binding(2) var tonemap_bloom: texture_2d<f32>;
@group(0) @binding(3) var tonemap_sampler: sampler;
@group(0) @binding(6) var<storage, read> tonemap_exposure: vec4f;

#if PAINTED
const TONEMAP_DITHER: f32 = 0.3;

fn tonemap_display(color: vec3f) -> vec3f {
    return clamp(color, vec3f(0.0), vec3f(effect.peak));
}
#else
const TONEMAP_DITHER: f32 = 1.0;

fn tonemap_curve(color: vec3f) -> vec3f {
    let light = max(color, vec3f(0.0));
#if NEUTRAL
    return saturate(curve_neutral(light));
#endif
#if FILMIC
    return saturate(curve_filmic(light));
#endif
#if AGX
    return saturate(curve_agx(light));
#endif
#if ACES
    return saturate(curve_aces(light));
#endif
#if REINHARD
    return saturate(curve_reinhard(light));
#endif
#if LUMINANCE
    return saturate(curve_luminance(light));
#endif
#if SOFT
    return saturate(curve_soft(light));
#endif
#if !NEUTRAL && !FILMIC && !AGX && !ACES && !REINHARD && !LUMINANCE && !SOFT
    return saturate(curve_own(light));
#endif
}

fn tonemap_display(color: vec3f) -> vec3f {
    let low = tonemap_curve(color);
    if (effect.peak <= 1.0) {
        return low;
    }
    let high = tonemap_curve(color / effect.peak) * effect.peak;
    let top = max(max(low.r, low.g), low.b);
    return mix(low, high, top * top);
}
#endif

#if LENS
fn tonemap_fringed(uv: vec2f) -> vec4f {
    let middle = textureSampleLevel(tonemap_source, tonemap_sampler, uv, 0.0);
    if lens.fringes == 0.0 {
        return middle;
    }
    let away = lens_whole(uv) - lens.distortion_center;
    let reach = away * dot(away, away) * lens.fringes / lens.part.zw;
    let count = clamp(lens.fringe_samples, 3u, 32u);
    var sum = vec3f(0.0);
    var total = vec3f(0.0);
    for (var k = 0u; k < count; k += 1u) {
        let t = f32(k) / f32(count - 1u);
        let hue = lens_hue(t);
        sum += effect_finite(textureSampleLevel(tonemap_source, tonemap_sampler, uv + reach * (t * 2.0 - 1.0), 0.0).rgb) * hue;
        total += hue;
    }
    let known = step(vec3f(0.0001), total);
    return vec4f(mix(effect_finite(middle.rgb), sum / max(total, vec3f(0.0001)), known), middle.a);
}
#endif

@fragment
fn tonemap_fragment(in: ScreenOut) -> @location(0) vec4f {
    var uv = in.uv;
#if LENS
    uv = lens_bent(in.uv);
    let source = tonemap_fringed(uv);
#else
    let source = textureSampleLevel(tonemap_source, tonemap_sampler, uv, 0.0);
#endif
#if SHEER
    let cover = clamp(max(source.a, max(max(source.r, source.g), source.b)), 0.0001, 1.0);
    let shares = (effect.flags & (EFFECT_PAINTED | EFFECT_OKLAB)) != 0u;
    let whole = select(1.0, cover, shares);
#else
    let whole = 1.0;
#endif
    var color = effect_light(source.rgb / whole) * whole * (effect.exposure * tonemap_exposure.x / effect_stored());
#if LENS
    color = lens_shaded(color, in.uv) * lens_covers(uv);
#endif
#if LIGHT
#if GRADE
    color = graded_light(graded(color));
#endif
    return vec4f(output_color(color), source.a);
#else
    if (effect.bloom > 0.0) {
        let glow = effect_finite(textureSampleLevel(tonemap_bloom, tonemap_sampler, uv, 0.0).rgb);
        if (effect.bloom_threshold > 0.0) {
            color += glow * effect.bloom;
        } else {
            color = mix(color, glow, min(effect.bloom, 1.0));
        }
    }
#if GRADE
    let mapped = graded_display(tonemap_display(graded(color)), effect.peak);
#else
    let mapped = tonemap_display(color);
#endif
    let shown = output_encoded(mapped) + (pixel_noise(in.position.xy) - 0.5) * TONEMAP_DITHER / 255.0;
#if ENCODE
#if SHEER
    return vec4f(max(output_encoded(mapped / cover) * cover, vec3f(0.0)), source.a);
#else
    return vec4f(max(shown, vec3f(0.0)), source.a);
#endif
#else
    return vec4f(max(output_linear(shown), vec3f(0.0)), source.a);
#endif
#endif
}
