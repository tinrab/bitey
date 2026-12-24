struct ClusterView {
    world_to_view: mat4x4f,
    view_to_clip: mat4x4f,
    last_world_to_view: mat4x4f,
    last_view_to_clip: mat4x4f,
    planes: array<vec4f, 6>,
    levels: array<vec4u, 16>,
    eye: vec3f,
    near: f32,
    size: vec2f,
    scale: f32,
    flat_view: u32,
    items: u32,
    layers: u32,
    level_count: u32,
    flags: u32,
    node_room: u32,
    cluster_room: u32,
    shown_room: u32,
    small: f32,
}

struct ClusterInstance {
    entity: u32,
    root: u32,
    flags: u32,
    layers: u32,
}

struct ClusterRow {
    around: vec4f,
    reach: vec4f,
    error: f32,
    points: u32,
    triangles: u32,
    counts: u32,
}

const CLUSTER_SHADOW: u32 = 1u;
const CLUSTER_SMALL: u32 = 2u;
const CLUSTER_MESH: u32 = 4u;
const CLUSTER_DOUBLE: u32 = 1u;
const CLUSTER_CASTS: u32 = 2u;
const CLUSTER_ALWAYS: u32 = 4u;
const CLUSTER_TURNED: u32 = 8u;
const CLUSTER_FORWARD: u32 = 16u;
const SHOWN_DOUBLE: u32 = 0x80000000u;
const SHOWN_TURNED: u32 = 0x40000000u;
const SHOWN_FORWARD: u32 = 0x20000000u;
const SHOWN_ENTITY: u32 = 0x1fffffffu;
const RASTER_WIDE: u32 = 256u;
const TASKS_WIDE: u32 = 256u;
