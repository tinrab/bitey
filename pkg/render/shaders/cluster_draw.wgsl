#import bitey::core

@group(1) @binding(0) var<storage, read> cluster_words: array<u32>;
@group(1) @binding(1) var<storage, read> shown: array<vec2u>;

#import bitey::cluster_words
#import bitey::cluster_place

struct ClusterVertex {
    @builtin(position) clip: vec4f,
#if !DEPTH
    @location(0) @interpolate(flat) id: u32,
#endif
}

@vertex
fn cluster_draw_vertex(@builtin(vertex_index) index: u32, @builtin(instance_index) drawn: u32) -> ClusterVertex {
    let record = shown[drawn];
    let row = cluster_row(record.y);
    let triangle = index / 3u;
    var out: ClusterVertex;
    out.clip = vec4f(0.0, 0.0, 0.0, 1.0);
#if !DEPTH
    out.id = ((drawn + 1u) << 7u) | triangle;
#endif
    if triangle >= cluster_triangles(row) {
        return out;
    }
    let instance = instances[record.x & SHOWN_ENTITY];
    var corner = index % 3u;
    if cluster_mirrored(instance, record) {
        corner = 2u - corner;
    }
    let point = cluster_words[row.points + cluster_corners(row, triangle)[corner]];
    let position = instance_point(instance, read_position(meshes[instance.mesh].first_vertex + point));
    out.clip = cluster_clip(instance, position);
    return out;
}

#if !DEPTH
@fragment
fn cluster_draw_fragment(in: ClusterVertex) -> @location(0) u32 {
    return in.id;
}
#endif
