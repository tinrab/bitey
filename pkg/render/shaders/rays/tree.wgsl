#import bitey::core

@group(1) @binding(0) var<storage, read> ray_rows: array<vec4u>;

struct RayPlace {
    row_x: vec4f,
    row_y: vec4f,
    row_z: vec4f,
    nodes_at: u32,
    triangles_at: u32,
    first_vertex: u32,
    entity: u32,
    solid: bool,
    casts: bool,
}

struct RayFound {
    distance: f32,
    uv: vec2f,
    vertices: vec3u,
    entity: u32,
    front: bool,
    found: bool,
}

const RAY_LEAF: u32 = 0x80000000u;
const RAY_NONE: u32 = 0xffffffffu;
const RAY_STACK: u32 = 64u;
const RAY_ENTITY: u32 = 0x7ffffffeu;
const RAY_UNCAST: u32 = 0x80000000u;

fn ray_place(index: u32) -> RayPlace {
    let at = ray_rows[0].y + index * 4u;
    let last = ray_rows[at + 3u];
    var out: RayPlace;
    out.row_x = bitcast<vec4f>(ray_rows[at]);
    out.row_y = bitcast<vec4f>(ray_rows[at + 1u]);
    out.row_z = bitcast<vec4f>(ray_rows[at + 2u]);
    out.nodes_at = last.x;
    out.triangles_at = last.y;
    out.first_vertex = last.z;
    out.entity = (last.w & RAY_ENTITY) >> 1u;
    out.solid = (last.w & 1u) == 1u;
    out.casts = (last.w & RAY_UNCAST) == 0u;
    return out;
}

fn ray_enter(low: vec3f, high: vec3f, origin: vec3f, inverse: vec3f, least: f32, most: f32) -> f32 {
    let a = (low - origin) * inverse;
    let b = (high - origin) * inverse;
    let near = min(a, b);
    let far = max(a, b);
    let start = max(max(near.x, near.y), max(near.z, least));
    let end = min(min(far.x, far.y), min(far.z, most));
    return select(-1.0, start, start <= end * 1.0000004);
}

fn ray_inverse(direction: vec3f) -> vec3f {
    let small = vec3f(1.0e-20);
    return 1.0 / select(direction, select(-small, small, direction >= vec3f(0.0)), abs(direction) < small);
}

fn ray_walk(origin: vec3f, direction: vec3f, most: f32, any: bool) -> RayFound {
    var best: RayFound;
    best.distance = most;
    var stack: array<u32, RAY_STACK>;
    var depth = 0u;
    var floor = 0u;
    var inside = false;
    var base = ray_rows[0].x;
    var from_here = origin;
    var along = direction;
    var inverse = ray_inverse(direction);
    var place: RayPlace;
    var link = 0u;
    for (var step = 0u; step < 4096u; step += 1u) {
        if (link & RAY_LEAF) == 0u {
            let at = base + link * 4u;
            let a = ray_rows[at];
            let b = ray_rows[at + 1u];
            let c = ray_rows[at + 2u];
            let d = ray_rows[at + 3u];
            let left = ray_enter(bitcast<vec3f>(a.xyz), bitcast<vec3f>(b.xyz), from_here, inverse, 0.0, best.distance);
            let right = ray_enter(bitcast<vec3f>(c.xyz), bitcast<vec3f>(d.xyz), from_here, inverse, 0.0, best.distance);
            let has_left = left >= 0.0 && a.w != RAY_NONE;
            let has_right = right >= 0.0 && c.w != RAY_NONE;
            if has_left && has_right {
                let swap = right < left;
                if depth < RAY_STACK {
                    stack[depth] = select(c.w, a.w, swap);
                    depth += 1u;
                }
                link = select(a.w, c.w, swap);
                continue;
            }
            if has_left || has_right {
                link = select(c.w, a.w, has_left);
                continue;
            }
        } else if !inside {
            place = ray_place(link & 0x0fffffffu);
            if (any && !place.casts) || (ray_rows[1].w != 0u && !ray_shown(place.entity)) {
                if depth == 0u {
                    break;
                }
                depth -= 1u;
                link = stack[depth];
                continue;
            }
            inside = true;
            floor = depth;
            base = place.nodes_at;
            from_here = vec3f(dot(place.row_x.xyz, origin) + place.row_x.w, dot(place.row_y.xyz, origin) + place.row_y.w, dot(place.row_z.xyz, origin) + place.row_z.w);
            along = vec3f(dot(place.row_x.xyz, direction), dot(place.row_y.xyz, direction), dot(place.row_z.xyz, direction));
            inverse = ray_inverse(along);
            link = 0u;
            continue;
        } else {
            let first = place.triangles_at + (link & 0x0fffffffu);
            let count = ((link >> 28u) & 7u) + 1u;
            for (var k = 0u; k < count; k += 1u) {
                let corners = ray_rows[first + k].xyz + place.first_vertex;
                let p = read_position(corners.x);
                let e1 = read_position(corners.y) - p;
                let e2 = read_position(corners.z) - p;
                let h = cross(along, e2);
                let det = dot(e1, h);
                if det == 0.0 {
                    continue;
                }
                let scale = 1.0 / det;
                let s = from_here - p;
                let u = dot(s, h) * scale;
                let q = cross(s, e1);
                let v = dot(along, q) * scale;
                let t = dot(e2, q) * scale;
                if u < 0.0 || v < 0.0 || u + v > 1.0 || t <= 0.0 || t >= best.distance {
                    continue;
                }
                if !place.solid && ray_passes(place.entity, corners, vec2f(u, v)) {
                    continue;
                }
                best.distance = t;
                best.uv = vec2f(u, v);
                best.vertices = corners;
                best.entity = place.entity;
                best.front = det > 0.0;
                best.found = true;
                if any {
                    return best;
                }
            }
        }
        if inside && depth == floor {
            inside = false;
            base = ray_rows[0].x;
            from_here = origin;
            along = direction;
            inverse = ray_inverse(direction);
        }
        if depth == 0u {
            break;
        }
        depth -= 1u;
        link = stack[depth];
    }
    return best;
}
