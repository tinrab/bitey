struct ClusterState {
    read: u32,
    late: u32,
    nodes: u32,
    clusters: u32,
    next_nodes: atomic<u32>,
    found_clusters: atomic<u32>,
    late_nodes: atomic<u32>,
    late_clusters: atomic<u32>,
    shown: array<atomic<u32>, 4>,
    first: array<u32, 4>,
}
