enable wgpu_ray_query;
#import bitey::core

@group(1) @binding(0) var<storage, read> ray_rows: array<vec4u>;
@group(1) @binding(1) var ray_scene: acceleration_structure;
@group(1) @binding(2) var<storage, read> ray_indices: array<u32>;

struct RayFound {
    distance: f32,
    uv: vec2f,
    vertices: vec3u,
    entity: u32,
    front: bool,
    found: bool,
}

const RAY_PLAIN: u32 = 3u;
const RAY_ASKED: u32 = 12u;
const RAY_CASTERS: u32 = 5u;

fn ray_corners(entity: u32, triangle: u32) -> vec3u {
    let mesh = meshes[instances[entity].mesh];
    let at = mesh.first_index + triangle * 3u;
    return vec3u(ray_indices[at], ray_indices[at + 1u], ray_indices[at + 2u]) + mesh.first_vertex;
}

fn ray_kept(best: RayFound, seen: RayIntersection) -> RayFound {
    if seen.kind == RAY_QUERY_INTERSECTION_NONE {
        return best;
    }
    var out: RayFound;
    out.entity = seen.instance_custom_data >> 1u;
    out.distance = seen.t;
    out.uv = seen.barycentrics;
    out.vertices = ray_corners(out.entity, seen.primitive_index);
    out.front = seen.front_face;
    out.found = true;
    return out;
}

fn ray_walk(origin: vec3f, direction: vec3f, most: f32, any: bool) -> RayFound {
    var best: RayFound;
    best.distance = most;
    let ends = select(RAY_FLAG_NONE, RAY_FLAG_TERMINATE_ON_FIRST_HIT, any);
    let casters = select(0xffu, RAY_CASTERS, any);
    var plain: ray_query;
    rayQueryInitialize(&plain, ray_scene, RayDesc(RAY_FLAG_FORCE_OPAQUE | ends, RAY_PLAIN & casters, 0.0, most, origin, direction));
    while rayQueryProceed(&plain) {
    }
    best = ray_kept(best, rayQueryGetCommittedIntersection(&plain));
    if ray_rows[1].z == 0u || (any && best.found) {
        return best;
    }
    var asked: ray_query;
    rayQueryInitialize(&asked, ray_scene, RayDesc(RAY_FLAG_FORCE_NO_OPAQUE | ends, RAY_ASKED & casters, 0.0, best.distance, origin, direction));
    while rayQueryProceed(&asked) {
        let seen = rayQueryGetCandidateIntersection(&asked);
        if seen.kind != RAY_QUERY_INTERSECTION_TRIANGLE {
            continue;
        }
        let entity = seen.instance_custom_data >> 1u;
        if !ray_shown(entity) {
            continue;
        }
        if (seen.instance_custom_data & 1u) == 0u && ray_passes(entity, ray_corners(entity, seen.primitive_index), seen.barycentrics) {
            continue;
        }
        rayQueryConfirmIntersection(&asked);
    }
    return ray_kept(best, rayQueryGetCommittedIntersection(&asked));
}
