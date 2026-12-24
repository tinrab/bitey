#import bitey::core

struct BeforeRow {
    row_x: vec4f,
    row_y: vec4f,
    row_z: vec4f,
    first: u32,
    kept: u32,
    spare_a: u32,
    spare_b: u32,
}

#if MOTION
@group(2) @binding(0) var<storage, read> before_rows: array<BeforeRow>;
@group(2) @binding(1) var<storage, read> before_positions: array<f32>;

fn instance_before(entity: u32, instance: Instance) -> Instance {
    let row = before_rows[entity];
    var out = instance;
    out.row_x = row.row_x;
    out.row_y = row.row_y;
    out.row_z = row.row_z;
    return out;
}

fn vertex_before(entity: u32, instance: Instance, index: u32) -> Vertex {
    var vertex = read_vertex(index);
    let row = before_rows[entity];
    if row.kept != 0u {
        let at = (row.first + index - meshes[instance.mesh].first_vertex) * 3u;
        vertex.position = vec3f(before_positions[at], before_positions[at + 1u], before_positions[at + 2u]);
    }
    return vertex;
}
#endif

struct PrepassOut {
#if NORMALS
    @location(0) normals: vec4f,
#if MOTION
    @location(1) motion: vec2f,
#endif
#else
    @location(0) motion: vec2f,
#endif
}
