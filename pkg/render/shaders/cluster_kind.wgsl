#import bitey::core

@group(1) @binding(0) var<storage, read> shown: array<vec2u>;
@group(1) @binding(1) var cluster_ids: texture_2d<u32>;

#import bitey::cluster_types

@vertex
fn cluster_kind_vertex(@builtin(vertex_index) index: u32) -> @builtin(position) vec4f {
    return screen_corner(index);
}

@fragment
fn cluster_kind_fragment(@builtin(position) at: vec4f) -> @builtin(frag_depth) f32 {
    let id = textureLoad(cluster_ids, vec2u(at.xy), 0).r;
    if id == 0u {
        discard;
    }
    let record = shown[(id >> 7u) - 1u];
    let row = materials[instances[record.x & SHOWN_ENTITY].material];
    let fogless = select(0u, 1u, (row.flags & 512u) != 0u);
    let forward = select(0u, 2u, (record.x & SHOWN_FORWARD) != 0u);
    return f32(row.kind * 4u + forward + fogless + 1u) / 4096.0;
}
