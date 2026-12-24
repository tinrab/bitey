#import bitey::core
#import bitey::scene_fog

struct WireRow {
    color: vec4f,
    width: f32,
    instance: u32,
    quads: u32,
    spare: u32,
}

@group(3) @binding(0) var<storage, read> wire_rows: array<WireRow>;
@group(3) @binding(1) var<storage, read> wire_indices: array<u32>;

struct WireVertex {
    @invariant @builtin(position) clip: vec4f,
    @location(0) corner: vec3f,
    @location(1) position: vec3f,
    @location(2) @interpolate(flat) color: vec4f,
    @location(3) @interpolate(flat) shown: vec4f,
}

fn wire_corner(first: u32, index: u32) -> vec3u {
    return vec3u(wire_indices[first + index], wire_indices[first + index + 1u], wire_indices[first + index + 2u]);
}

fn wire_shown(mesh: MeshRow, triangle: u32) -> vec3f {
    let other = triangle ^ 1u;
    if other * 3u + 2u >= mesh.indices {
        return vec3f(1.0);
    }
    let own = wire_corner(mesh.first_index, triangle * 3u);
    let next = wire_corner(mesh.first_index, other * 3u);
    let shared_corner = vec3<bool>(any(next == vec3u(own.x)), any(next == vec3u(own.y)), any(next == vec3u(own.z)));
    if shared_corner.y && shared_corner.z && !shared_corner.x {
        return vec3f(0.0, 1.0, 1.0);
    }
    if shared_corner.x && shared_corner.z && !shared_corner.y {
        return vec3f(1.0, 0.0, 1.0);
    }
    if shared_corner.x && shared_corner.y && !shared_corner.z {
        return vec3f(1.0, 1.0, 0.0);
    }
    return vec3f(1.0);
}

@vertex
fn wire_vertex(@builtin(vertex_index) index: u32, @builtin(instance_index) drawn: u32) -> WireVertex {
    let row = wire_rows[drawn];
    let instance = instance_faced(instances[row.instance], view.up.xyz, view.back.xyz);
    let mesh = meshes[instance.mesh];
    let placed = placed_vertex(row.instance, instance, mesh.first_vertex + wire_indices[mesh.first_index + index]);
    var out: WireVertex;
    out.clip = placed_clip(placed);
    out.position = placed.position;
    out.corner = vec3f(vec3u(index % 3u) == vec3u(0u, 1u, 2u));
    out.color = row.color;
    out.shown = vec4f(1.0, 1.0, 1.0, row.width);
    if row.quads != 0u {
        out.shown = vec4f(wire_shown(mesh, index / 3u), row.width);
    }
    return out;
}

@fragment
fn wire_fragment(in: WireVertex) -> @location(0) vec4f {
    let slope = sqrt(dpdx(in.corner) * dpdx(in.corner) + dpdy(in.corner) * dpdy(in.corner));
    let away = in.corner / max(slope, vec3f(0.0000001)) + (1.0 - in.shown.xyz) * 1.0e6;
    let nearest = min(away.x, min(away.y, away.z));
    let alpha = in.color.a * saturate(in.shown.w * 0.5 + 0.5 - nearest);
    if alpha <= 0.0 {
        discard;
    }
    return painted(scene_fog(vec4f(in.color.rgb * alpha, alpha), in.position));
}
