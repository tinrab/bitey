#import bitey::screen

#if SAMPLES
@group(0) @binding(0) var marks_depth: texture_depth_multisampled_2d;

@fragment
fn marks_copy(in: ScreenOut, @builtin(sample_index) place: u32) -> @builtin(frag_depth) f32 {
    let depth = textureLoad(marks_depth, vec2i(in.position.xy), place);
#else
@group(0) @binding(0) var marks_depth: texture_depth_2d;

@fragment
fn marks_copy(in: ScreenOut) -> @builtin(frag_depth) f32 {
    let depth = textureLoad(marks_depth, vec2i(in.position.xy), 0);
#endif
#if FILL
    return max(depth - 1.2e-7, 0.0);
#else
    return depth;
#endif
}
