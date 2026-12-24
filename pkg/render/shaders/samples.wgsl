#import bitey::screen
#import bitey::effect

#if DEPTHS
@group(0) @binding(1) var samples_depth: texture_depth_multisampled_2d;
@group(0) @binding(2) var samples_normals: texture_multisampled_2d<f32>;
@group(0) @binding(3) var samples_motion: texture_multisampled_2d<f32>;

struct SamplesOut {
    @builtin(frag_depth) depth: f32,
#if NORMALS
    @location(0) normals: vec4f,
#endif
#if NORMALS && MOTIONS
    @location(1) motion: vec4f,
#endif
#if !NORMALS && MOTIONS
    @location(0) motion: vec4f,
#endif
}

@fragment
fn samples_first(in: ScreenOut) -> SamplesOut {
    let at = vec2i(in.position.xy);
    var out: SamplesOut;
    out.depth = textureLoad(samples_depth, at, 0);
#if NORMALS
    out.normals = textureLoad(samples_normals, at, 0);
#endif
#if MOTIONS
    out.motion = textureLoad(samples_motion, at, 0);
#endif
    return out;
}
#else
@group(0) @binding(1) var samples_color: texture_multisampled_2d<f32>;

@fragment
fn samples_join(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.position.xy);
    let count = i32(textureNumSamples(samples_color));
    var sum = vec3f(0.0);
    var total = 0.0;
    var alpha = 0.0;
    for (var k = 0; k < count; k += 1) {
        let one = textureLoad(samples_color, at, k);
        let color = effect_finite(one.rgb);
        let weight = 1.0 / (1.0 + max(max(color.r, color.g), color.b) * effect.exposure * effect.measured / effect_stored());
        sum += color * weight;
        total += weight;
        alpha += one.a;
    }
    return vec4f(sum / total, alpha / f32(count));
}
#endif
