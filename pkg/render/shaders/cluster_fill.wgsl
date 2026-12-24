#import bitey::cluster_types
#import bitey::cluster_state

struct ClusterDraw {
    indices: u32,
    instances: u32,
    first_index: u32,
    base_vertex: i32,
    first_instance: u32,
}

struct ClusterArguments {
    nodes: vec3u,
    clusters_x: u32,
    clusters_y: u32,
    clusters_z: u32,
    raster_x: u32,
    raster_y: u32,
    raster_z: u32,
    single: ClusterDraw,
    both: ClusterDraw,
    single_tasks_x: u32,
    single_tasks_y: u32,
    single_tasks_z: u32,
    both_tasks_x: u32,
    both_tasks_y: u32,
    both_tasks_z: u32,
    ranges: array<vec2u, 4>,
}

@group(0) @binding(0) var<uniform> cluster_view: ClusterView;
@group(0) @binding(1) var<storage, read_write> state: ClusterState;
@group(0) @binding(2) var<storage, read_write> arguments: ClusterArguments;

const CLUSTER_CORNERS: u32 = 372u;

fn groups(count: u32) -> u32 {
    return (count + 63u) / 64u;
}

fn point_at_nodes(count: u32) {
    let kept = min(count, cluster_view.node_room);
    state.nodes = kept;
    atomicStore(&state.next_nodes, 0u);
    arguments.nodes = vec3u(groups(kept), 1u, 1u);
}

@compute @workgroup_size(1)
fn begin() {
    state.read = 1u;
    state.late = 0u;
    state.nodes = 0u;
    state.clusters = 0u;
    atomicStore(&state.next_nodes, 0u);
    atomicStore(&state.found_clusters, 0u);
    atomicStore(&state.late_nodes, 0u);
    atomicStore(&state.late_clusters, 0u);
    for (var i = 0u; i < 4u; i += 1u) {
        atomicStore(&state.shown[i], 0u);
        state.first[i] = 0u;
    }
}

@compute @workgroup_size(1)
fn deeper() {
    state.read = select(0u, 1u, state.read == 0u);
    point_at_nodes(atomicLoad(&state.next_nodes));
}

@compute @workgroup_size(1)
fn again() {
    state.late = 1u;
    state.read = 2u;
    point_at_nodes(atomicLoad(&state.late_nodes));
}

@compute @workgroup_size(1)
fn gather() {
    var count = atomicLoad(&state.found_clusters);
    if state.late != 0u {
        count = atomicLoad(&state.late_clusters);
    }
    let kept = min(count, cluster_view.cluster_room);
    state.clusters = kept;
    arguments.clusters_x = groups(kept);
    arguments.clusters_y = 1u;
    arguments.clusters_z = 1u;
}

fn wide(count: u32, across: u32) -> vec3u {
    return vec3u(min(count, across), (count + across - 1u) / across, min(count, 1u));
}

@compute @workgroup_size(1)
fn finish() {
    var counts: array<u32, 3>;
    var firsts: array<u32, 3>;
    for (var i = 0u; i < 3u; i += 1u) {
        let total = min(atomicLoad(&state.shown[i]), cluster_view.shown_room);
        counts[i] = total - state.first[i];
        firsts[i] = i * cluster_view.shown_room + state.first[i];
        state.first[i] = total;
        arguments.ranges[i] = vec2u(firsts[i], counts[i]);
    }
    arguments.single = ClusterDraw(CLUSTER_CORNERS, counts[0], 0u, 0, firsts[0]);
    arguments.both = ClusterDraw(CLUSTER_CORNERS, counts[1], 0u, 0, firsts[1]);
    let raster = wide(counts[2], RASTER_WIDE);
    arguments.raster_x = raster.x;
    arguments.raster_y = raster.y;
    arguments.raster_z = raster.z;
    let single = wide(counts[0], TASKS_WIDE);
    arguments.single_tasks_x = single.x;
    arguments.single_tasks_y = single.y;
    arguments.single_tasks_z = single.z;
    let both = wide(counts[1], TASKS_WIDE);
    arguments.both_tasks_x = both.x;
    arguments.both_tasks_y = both.y;
    arguments.both_tasks_z = both.z;
}
