#import bitey::core

@group(1) @binding(0) var<storage, read> cluster_pixels: array<vec2u>;

struct ClusterPixel {
    @builtin(frag_depth) depth: f32,
    @location(0) id: u32,
}

@vertex
fn cluster_resolve_vertex(@builtin(vertex_index) index: u32) -> @builtin(position) vec4f {
    return screen_corner(index);
}

@fragment
fn cluster_resolve_fragment(@builtin(position) at: vec4f) -> ClusterPixel {
    let pixel = vec2u(at.xy);
    let found = cluster_pixels[pixel.y * u32(view.size.x) + pixel.x];
    if found.x == 0u {
        discard;
    }
    return ClusterPixel(bitcast<f32>(found.y), found.x);
}
