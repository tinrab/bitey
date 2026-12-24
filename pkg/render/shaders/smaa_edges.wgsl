#import bitey::screen
#import bitey::effect

@group(0) @binding(1) var smaa_source: texture_2d<f32>;

#if LOW
const SMAA_LEAST: f32 = 0.15;
#endif
#if MEDIUM
const SMAA_LEAST: f32 = 0.1;
#endif
#if HIGH
const SMAA_LEAST: f32 = 0.08;
#endif
#if ULTRA
const SMAA_LEAST: f32 = 0.05;
#endif

fn smaa_luma(at: vec2i) -> f32 {
    let last = vec2i(textureDimensions(smaa_source)) - 1;
    return sqrt(effect_luminance(textureLoad(smaa_source, clamp(at, vec2i(0), last), 0).rgb));
}

@fragment
fn smaa_edges(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.position.xy);
    let middle = smaa_luma(at);
    let left = abs(middle - smaa_luma(at + vec2i(-1, 0)));
    let up = abs(middle - smaa_luma(at + vec2i(0, -1)));
    if (max(left, up) < SMAA_LEAST) {
        discard;
    }
    let right = abs(middle - smaa_luma(at + vec2i(1, 0)));
    let down = abs(middle - smaa_luma(at + vec2i(0, 1)));
    let far_left = abs(smaa_luma(at + vec2i(-1, 0)) - smaa_luma(at + vec2i(-2, 0)));
    let far_up = abs(smaa_luma(at + vec2i(0, -1)) - smaa_luma(at + vec2i(0, -2)));
    let most = max(max(max(left, right), max(up, down)), max(far_left, far_up));
    let edges = vec2f(vec2f(left, up) >= vec2f(max(SMAA_LEAST, most * 0.5)));
    return vec4f(edges, 0.0, 0.0);
}
