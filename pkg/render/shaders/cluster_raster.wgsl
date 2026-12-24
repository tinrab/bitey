#import bitey::core

@group(1) @binding(0) var<storage, read> cluster_words: array<u32>;
@group(1) @binding(1) var<storage, read> shown: array<vec2u>;
@group(1) @binding(2) var<storage, read> cluster_range: array<vec2u>;
@group(1) @binding(3) var<storage, read_write> pixels: array<atomic<u64>>;

#import bitey::cluster_words
#import bitey::cluster_place

var<workgroup> points: array<vec3f, 64>;

fn crossed(a: vec2i, b: vec2i) -> i32 {
    return a.x * b.y - a.y * b.x;
}

fn edge_bias(edge: vec2i) -> i32 {
    let owns = (edge.y == 0 && edge.x > 0) || edge.y < 0;
    return select(-1, 0, owns);
}

fn fill_triangle(corners: vec3u, id: u32, mirrored: bool, both: bool) {
    let a = points[corners.x];
    var b = points[corners.y];
    var c = points[corners.z];
    let pa = vec2i(round(a.xy * 256.0));
    var pb = vec2i(round(b.xy * 256.0));
    var pc = vec2i(round(c.xy * 256.0));
    var area = crossed(pb - pa, pc - pa);
    if area == 0 || (!both && (area > 0) != mirrored) {
        return;
    }
    if area < 0 {
        let swapped = pb;
        pb = pc;
        pc = swapped;
        let point = b;
        b = c;
        c = point;
        area = -area;
    }
    let size = vec2i(view.size);
    let low = max((min(pa, min(pb, pc)) + 127) >> vec2u(8u), vec2i(0));
    let high = min((max(pa, max(pb, pc)) - 128) >> vec2u(8u), size - 1);
    if any(low > high) {
        return;
    }
    let ab = pb - pa;
    let bc = pc - pb;
    let ca = pa - pc;
    let begin = low * 256 + 128;
    let bias = vec3i(edge_bias(bc), edge_bias(ca), edge_bias(ab));
    var row = vec3i(crossed(bc, begin - pb), crossed(ca, begin - pc), crossed(ab, begin - pa)) + bias;
    let right = vec3i(bc.y, ca.y, ab.y) * -256;
    let down = vec3i(bc.x, ca.x, ab.x) * 256;
    let share = 1.0 / f32(area);
    for (var y = low.y; y <= high.y; y += 1) {
        var inside = row;
        for (var x = low.x; x <= high.x; x += 1) {
            if (inside.x | inside.y | inside.z) >= 0 {
                let weights = vec3f(inside - bias) * share;
                let depth = saturate(a.z + weights.y * (b.z - a.z) + weights.z * (c.z - a.z));
                atomicMax(&pixels[u32(y * size.x + x)], (u64(bitcast<u32>(depth)) << 32u) | u64(id));
            }
            inside += right;
        }
        row += down;
    }
}

@compute @workgroup_size(64)
fn cluster_raster_compute(@builtin(workgroup_id) group: vec3u, @builtin(local_invocation_index) local: u32) {
    let range = cluster_range[15];
    let index = group.y * RASTER_WIDE + group.x;
    let live = index < range.y;
    let drawn = range.x + index;
    let record = shown[drawn];
    let row = cluster_row(record.y);
    let instance = instances[record.x & SHOWN_ENTITY];
    if live && local < cluster_points(row) {
        let position = instance_point(instance, read_position(meshes[instance.mesh].first_vertex + cluster_words[row.points + local]));
        let clip = cluster_clip(instance, position);
        let point = clip.xyz / clip.w;
        points[local] = vec3f((point.x * 0.5 + 0.5) * view.size.x, (0.5 - point.y * 0.5) * view.size.y, point.z);
    }
    workgroupBarrier();
    if live {
        let mirrored = cluster_mirrored(instance, record);
        let both = (record.x & SHOWN_DOUBLE) != 0u;
        for (var t = local; t < cluster_triangles(row); t += 64u) {
            fill_triangle(cluster_corners(row, t), ((drawn + 1u) << 7u) | t, mirrored, both);
        }
    }
}
