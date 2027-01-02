enable wgpu_mesh_shader;
#import bitey::core

@group(1) @binding(0) var<storage, read> cluster_words: array<u32>;
@group(1) @binding(1) var<storage, read> shown: array<vec2u>;
@group(1) @binding(2) var<storage, read> cluster_range: array<vec2u>;

#import bitey::cluster_words
#import bitey::cluster_place

struct ClusterPoint {
    @builtin(position) clip: vec4f,
}

struct ClusterTriangle {
    @builtin(triangle_indices) corners: vec3u,
#if !DEPTH
    @per_primitive @location(0) @interpolate(flat) id: u32,
#endif
}

struct ClusterMesh {
    @builtin(vertices) points: array<ClusterPoint, 64>,
    @builtin(primitives) triangles: array<ClusterTriangle, 124>,
    @builtin(vertex_count) point_count: u32,
    @builtin(primitive_count) triangle_count: u32,
}

var<workgroup> made: ClusterMesh;

@mesh(made) @workgroup_size(64)
fn cluster_mesh_mesh(@builtin(workgroup_id) group: vec3u, @builtin(local_invocation_index) local: u32) {
#if BOTH
    let range = cluster_range[14];
#else
    let range = cluster_range[13];
#endif
    let index = group.y * TASKS_WIDE + group.x;
    let live = index < range.y;
    let drawn = range.x + index;
    let record = shown[select(0u, drawn, live)];
    let row = cluster_row(record.y);
    let triangles = cluster_triangles(row);
    made.point_count = select(0u, cluster_points(row), live);
    made.triangle_count = select(0u, triangles, live);
    if !live {
        return;
    }
    let instance = instances[record.x & SHOWN_ENTITY];
    if local < cluster_points(row) {
        let point = cluster_words[row.points + local];
        let position = instance_point(instance, read_position(meshes[instance.mesh].first_vertex + point));
        made.points[local].clip = cluster_clip(instance, position);
    }
    let mirrored = cluster_mirrored(instance, record);
    for (var t = local; t < triangles; t += 64u) {
        let corners = cluster_corners(row, t);
        made.triangles[t].corners = select(corners, corners.zyx, mirrored);
#if !DEPTH
        made.triangles[t].id = ((drawn + 1u) << 7u) | t;
#endif
    }
}

#if !DEPTH
struct ClusterDrawn {
    @per_primitive @location(0) @interpolate(flat) id: u32,
}

@fragment
fn cluster_mesh_fragment(in: ClusterDrawn) -> @location(0) u32 {
    return in.id;
}
#endif
