#import bitey::screen

@group(0) @binding(0) var stack_source: texture_2d<f32>;
@group(0) @binding(1) var stack_sampler: sampler;

@fragment
fn stack_fragment(in: ScreenOut) -> @location(0) vec4f {
    return textureSample(stack_source, stack_sampler, in.uv);
}
