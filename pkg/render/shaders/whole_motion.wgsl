#import bitey::screen
#import bitey::effect
#import bitey::moved

struct WholeRow {
    last_from_now: mat4x4f,
    jitter: vec2f,
    size: vec2f,
}

@group(0) @binding(1) var<uniform> whole: WholeRow;
@group(0) @binding(2) var whole_depth: texture_depth_2d;
@group(0) @binding(3) var whole_held: texture_2d<f32>;

@fragment
fn whole_motion(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.position.xy);
    let depth = textureLoad(whole_depth, at, 0);
    let held = textureLoad(whole_held, at, 0).xy;
    if moved_is_held(held, depth) {
        return vec4f(held, 0.0, 0.0);
    }
    return vec4f(moved_by_camera(whole.last_from_now, whole.jitter, whole.size, at, depth), 0.0, 0.0);
}
