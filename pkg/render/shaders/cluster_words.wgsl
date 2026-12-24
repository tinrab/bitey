#import bitey::cluster_types

fn cluster_sphere(at: u32) -> vec4f {
    return vec4f(bitcast<f32>(cluster_words[at]), bitcast<f32>(cluster_words[at + 1u]), bitcast<f32>(cluster_words[at + 2u]), bitcast<f32>(cluster_words[at + 3u]));
}

fn cluster_row(at: u32) -> ClusterRow {
    var out: ClusterRow;
    out.around = cluster_sphere(at);
    out.reach = cluster_sphere(at + 4u);
    out.error = bitcast<f32>(cluster_words[at + 8u]);
    out.points = at + cluster_words[at + 9u];
    out.triangles = at + cluster_words[at + 10u];
    out.counts = cluster_words[at + 11u];
    return out;
}

fn cluster_corners(row: ClusterRow, triangle: u32) -> vec3u {
    let word = cluster_words[row.triangles + triangle];
    return vec3u(word & 255u, (word >> 8u) & 255u, (word >> 16u) & 255u);
}

fn cluster_triangles(row: ClusterRow) -> u32 {
    return (row.counts >> 8u) & 255u;
}

fn cluster_points(row: ClusterRow) -> u32 {
    return row.counts & 255u;
}
