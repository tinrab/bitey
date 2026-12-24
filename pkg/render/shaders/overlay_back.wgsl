#import bitey::screen

@group(0) @binding(0) var back_source: texture_2d<f32>;
@group(0) @binding(1) var back_sampler: sampler;

fn back_tap(uv: vec2f, x: f32, y: f32) -> vec4f {
    let texel = 1.0 / vec2f(textureDimensions(back_source));
    return textureSampleLevel(back_source, back_sampler, uv + vec2f(x, y) * texel, 0.0);
}

@fragment
fn back_down(in: ScreenOut) -> @location(0) vec4f {
    let near = back_tap(in.uv, -0.75, -0.75) + back_tap(in.uv, 0.75, -0.75) + back_tap(in.uv, -0.75, 0.75) + back_tap(in.uv, 0.75, 0.75);
    return vec4f(near.rgb * 0.25, 1.0);
}
