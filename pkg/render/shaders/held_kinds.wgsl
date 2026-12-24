#import bitey::screen

@group(0) @binding(0) var held_normals: texture_2d<f32>;

@fragment
fn held_kinds_fragment(in: ScreenOut) -> @builtin(frag_depth) f32 {
    return textureLoad(held_normals, vec2i(in.position.xy), 0).a / 1024.0;
}
