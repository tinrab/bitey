#import bitey::cluster_types
#import bitey::cluster_state
#import bitey::frustum

struct ClusterPlace {
    row_x: vec4f,
    row_y: vec4f,
    row_z: vec4f,
    mesh: u32,
    material: u32,
    flags: u32,
    entity: u32,
}

@group(0) @binding(0) var<uniform> cluster_view: ClusterView;
@group(0) @binding(1) var<storage, read> cluster_words: array<u32>;
@group(0) @binding(2) var<storage, read> places: array<ClusterPlace>;
@group(0) @binding(3) var<storage, read> last_places: array<ClusterPlace>;
@group(0) @binding(4) var<storage, read> listed: array<ClusterInstance>;
@group(0) @binding(5) var<storage, read_write> state: ClusterState;
@group(0) @binding(6) var<storage, read_write> queue: array<vec2u>;
@group(0) @binding(7) var<storage, read_write> shown: array<vec2u>;
@group(0) @binding(8) var<storage, read> pyramid: array<f32>;

#import bitey::cluster_words

fn placed_point(place: ClusterPlace, p: vec3f) -> vec3f {
    let at = vec4f(p, 1.0);
    return vec3f(dot(place.row_x, at), dot(place.row_y, at), dot(place.row_z, at));
}

fn placed_scale(place: ClusterPlace) -> f32 {
    let x = vec3f(place.row_x.x, place.row_y.x, place.row_z.x);
    let y = vec3f(place.row_x.y, place.row_y.y, place.row_z.y);
    let z = vec3f(place.row_x.z, place.row_y.z, place.row_z.z);
    return sqrt(max(dot(x, x), max(dot(y, y), dot(z, z))));
}

fn placed_sphere(place: ClusterPlace, sphere: vec4f) -> vec4f {
    return vec4f(placed_point(place, sphere.xyz), sphere.w * placed_scale(place));
}

fn error_pixels(place: ClusterPlace, reach: vec4f, error: f32) -> f32 {
    let size = error * placed_scale(place) * cluster_view.scale;
    if cluster_view.flat_view != 0u {
        return size;
    }
    let sphere = placed_sphere(place, reach);
    return size / max(distance(sphere.xyz, cluster_view.eye) - sphere.w, cluster_view.near);
}

fn in_frustum(sphere: vec4f) -> bool {
    for (var i = 0u; i < 6u; i += 1u) {
        if sphere_outside(cluster_view.planes[i], sphere) {
            return false;
        }
    }
    return true;
}

fn pyramid_depth(level: vec4u, at: vec2u) -> f32 {
    let inside = min(at, level.yz - 1u);
    return pyramid[level.x + inside.y * level.y + inside.x];
}

fn is_hidden(sphere: vec4f, to_view: mat4x4f, to_clip: mat4x4f) -> bool {
    if cluster_view.level_count == 0u {
        return false;
    }
    let center = (to_view * vec4f(sphere.xyz, 1.0)).xyz;
    let box = box_on_screen(center, sphere.w, to_clip);
    if box.crosses {
        return false;
    }
    let first = box_first(box, cluster_view.size);
    let last = box_last(box, cluster_view.size);
    var level = 0u;
    while level + 1u < cluster_view.level_count {
        let reach = (last >> vec2u(level)) - (first >> vec2u(level));
        if max(reach.x, reach.y) <= 1u {
            break;
        }
        level += 1u;
    }
    let row = cluster_view.levels[level];
    let a = first >> vec2u(level);
    let b = last >> vec2u(level);
    let top = min(pyramid_depth(row, a), pyramid_depth(row, vec2u(b.x, a.y)));
    let bottom = min(pyramid_depth(row, vec2u(a.x, b.y)), pyramid_depth(row, b));
    return box_behind(box, min(top, bottom));
}

fn occluded(entity: u32, around: vec4f, now: vec4f) -> bool {
    if state.late == 0u {
        return is_hidden(placed_sphere(last_places[entity], around), cluster_view.last_world_to_view, cluster_view.last_view_to_clip);
    }
    return is_hidden(now, cluster_view.world_to_view, cluster_view.view_to_clip);
}

fn cluster_region(index: u32) -> u32 {
    return cluster_view.node_room * 3u + cluster_view.cluster_room * index;
}

fn add_node(item: vec2u) {
    let slot = atomicAdd(&state.next_nodes, 1u);
    if slot < cluster_view.node_room {
        queue[select(0u, 1u, state.read == 0u) * cluster_view.node_room + slot] = item;
    }
}

fn add_cluster(item: vec2u) {
    if state.late == 0u {
        let slot = atomicAdd(&state.found_clusters, 1u);
        if slot < cluster_view.cluster_room {
            queue[cluster_region(0u) + slot] = item;
        }
        return;
    }
    let slot = atomicAdd(&state.late_clusters, 1u);
    if slot < cluster_view.cluster_room {
        queue[cluster_region(1u) + slot] = item;
    }
}

@compute @workgroup_size(64)
fn start(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= cluster_view.items {
        return;
    }
    let row = listed[id.x];
    if (row.layers & cluster_view.layers) == 0u {
        return;
    }
    if (cluster_view.flags & CLUSTER_SHADOW) != 0u && (row.flags & CLUSTER_CASTS) == 0u {
        return;
    }
    add_node(vec2u(id.x, row.root));
}

@compute @workgroup_size(64)
fn nodes(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= state.nodes {
        return;
    }
    let item = queue[state.read * cluster_view.node_room + id.x];
    let row = listed[item.x];
    let place = places[row.entity];
    if error_pixels(place, cluster_sphere(item.y + 4u), bitcast<f32>(cluster_words[item.y + 8u])) <= 1.0 {
        return;
    }
    let around = cluster_sphere(item.y);
    let sphere = placed_sphere(place, around);
    if (row.flags & CLUSTER_ALWAYS) == 0u && !in_frustum(sphere) {
        return;
    }
    if occluded(row.entity, around, sphere) {
        if state.late == 0u {
            let slot = atomicAdd(&state.late_nodes, 1u);
            if slot < cluster_view.node_room {
                queue[2u * cluster_view.node_room + slot] = item;
            }
        }
        return;
    }
    let child = item.y + cluster_words[item.y + 9u];
    let count = cluster_words[item.y + 10u];
    let leaf = cluster_words[item.y + 11u] != 0u;
    for (var i = 0u; i < count; i += 1u) {
        let next = vec2u(item.x, child + i * 12u);
        if leaf {
            add_cluster(next);
        } else {
            add_node(next);
        }
    }
}

fn is_small(sphere: vec4f) -> bool {
    if (cluster_view.flags & CLUSTER_SMALL) == 0u {
        return false;
    }
    if cluster_view.flat_view != 0u {
        return sphere.w * cluster_view.scale < cluster_view.small;
    }
    let ahead = -(cluster_view.world_to_view * vec4f(sphere.xyz, 1.0)).z - sphere.w;
    return ahead > cluster_view.near && sphere.w * cluster_view.scale < cluster_view.small * ahead;
}

@compute @workgroup_size(64)
fn clusters(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= state.clusters {
        return;
    }
    let item = queue[cluster_region(state.late) + id.x];
    let row = listed[item.x];
    let place = places[row.entity];
    if error_pixels(place, cluster_sphere(item.y + 4u), bitcast<f32>(cluster_words[item.y + 8u])) > 1.0 {
        return;
    }
    let around = cluster_sphere(item.y);
    let sphere = placed_sphere(place, around);
    if (row.flags & CLUSTER_ALWAYS) == 0u && !in_frustum(sphere) {
        return;
    }
    if occluded(row.entity, around, sphere) {
        if state.late == 0u {
            let slot = atomicAdd(&state.late_clusters, 1u);
            if slot < cluster_view.cluster_room {
                queue[cluster_region(1u) + slot] = item;
            }
        }
        return;
    }
    let both = (row.flags & CLUSTER_DOUBLE) != 0u;
    var bucket = select(0u, 1u, both);
    if is_small(sphere) {
        bucket = 2u;
    }
    let slot = atomicAdd(&state.shown[bucket], 1u);
    if slot < cluster_view.shown_room {
        shown[bucket * cluster_view.shown_room + slot] = vec2u(row.entity | select(0u, SHOWN_DOUBLE, both) | select(0u, SHOWN_TURNED, (row.flags & CLUSTER_TURNED) != 0u) | select(0u, SHOWN_FORWARD, (row.flags & CLUSTER_FORWARD) != 0u), item.y);
    }
}
