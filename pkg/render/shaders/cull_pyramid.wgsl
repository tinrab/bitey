struct PyramidLevel {
    from_offset: u32,
    from_width: u32,
    to_offset: u32,
    to_width: u32,
    to_height: u32,
    depth_width: u32,
    depth_height: u32,
    from_height: u32,
}

@group(0) @binding(0) var<uniform> level: PyramidLevel;
@group(0) @binding(1) var<storage, read_write> pyramid: array<f32>;

#if FIRST_LEVEL
@group(1) @binding(0) var depth: texture_depth_2d;

fn child(at: vec2u) -> f32 {
    if at.x >= level.depth_width || at.y >= level.depth_height {
        return 1.0;
    }
    return textureLoad(depth, at, 0);
}
#else
fn child(at: vec2u) -> f32 {
    let near = min(at, vec2u(level.from_width, level.from_height) - 1u);
    return pyramid[level.from_offset + near.y * level.from_width + near.x];
}
#endif

@compute @workgroup_size(8, 8)
fn cull_pyramid_compute(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= level.to_width || id.y >= level.to_height {
        return;
    }
    let at = id.xy * 2u;
    let top = min(child(at), child(at + vec2u(1u, 0u)));
    let bottom = min(child(at + vec2u(0u, 1u)), child(at + vec2u(1u, 1u)));
    pyramid[level.to_offset + id.y * level.to_width + id.x] = min(top, bottom);
}
