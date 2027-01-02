#import bitey::core

@group(3) @binding(0) var<storage, read> cluster_words: array<u32>;
@group(3) @binding(1) var<storage, read> shown: array<vec2u>;
@group(3) @binding(2) var cluster_ids: texture_2d<u32>;
@group(3) @binding(3) var<uniform> cluster_view: ClusterView;
@group(3) @binding(4) var<storage, read> last_places: array<Instance>;

#import bitey::cluster_words

struct ClusterHit {
    share: vec3f,
    points: vec3u,
    entity: u32,
    seen: MaterialVarying,
    front: bool,
    cluster: u32,
    triangle: u32,
}

fn crossed(a: vec2f, b: vec2f) -> f32 {
    return a.x * b.y - a.y * b.x;
}

fn corner_shares(a: vec4f, b: vec4f, c: vec4f, at: vec2f) -> vec3f {
    let from_a = a.xy - at * a.w;
    let from_b = b.xy - at * b.w;
    let from_c = c.xy - at * c.w;
    return vec3f(crossed(from_b, from_c), crossed(from_c, from_a), crossed(from_a, from_b));
}

fn cluster_hit(id: u32, at: vec4f) -> ClusterHit {
    let record = shown[(id >> 7u) - 1u];
    let row = cluster_row(record.y);
    let triangle = id & 127u;
    let corners = cluster_corners(row, triangle);
    let instance = instances[record.x & SHOWN_ENTITY];
    let first = meshes[instance.mesh].first_vertex;
    let entity = record.x & SHOWN_ENTITY;
    let a = placed_vertex(entity, instance, first + cluster_words[row.points + corners.x]);
    let b = placed_vertex(entity, instance, first + cluster_words[row.points + corners.y]);
    let c = placed_vertex(entity, instance, first + cluster_words[row.points + corners.z]);
    let clip_a = view.world_to_clip * vec4f(a.position, 1.0);
    let clip_b = view.world_to_clip * vec4f(b.position, 1.0);
    let clip_c = view.world_to_clip * vec4f(c.position, 1.0);
    let step = 2.0 * view.texel;
    let place = vec2f(at.x * step.x - 1.0, 1.0 - at.y * step.y);
    let raw = corner_shares(clip_a, clip_b, clip_c, place);
    let raw_x = corner_shares(clip_a, clip_b, clip_c, place + vec2f(step.x, 0.0));
    let raw_y = corner_shares(clip_a, clip_b, clip_c, place - vec2f(0.0, step.y));
    let sum = raw.x + raw.y + raw.z;
    let safe = select(sum, 1.0e-20, sum == 0.0);
    let share = clamp(raw / safe, vec3f(0.0), vec3f(1.0));
    let share_x = raw_x / select(raw_x.x + raw_x.y + raw_x.z, safe, raw_x.x + raw_x.y + raw_x.z == 0.0);
    let share_y = raw_y / select(raw_y.x + raw_y.y + raw_y.z, safe, raw_y.x + raw_y.y + raw_y.z == 0.0);
    let exact = raw / safe;
    let uvs = mat3x2f(a.uv, b.uv, c.uv);
    cluster_dx = uvs * (share_x - exact);
    cluster_dy = uvs * (share_y - exact);
    let places = mat3x3f(a.position, b.position, c.position);
    cluster_place_dx = places * (share_x - exact);
    cluster_place_dy = places * (share_y - exact);
    let low = f32(id & 0xffffu);
    let high = f32(id >> 16u);
    cluster_even_x = dpdxFine(low) == 0.0 && dpdxFine(high) == 0.0;
    cluster_even_y = dpdyFine(low) == 0.0 && dpdyFine(high) == 0.0;
    var out: ClusterHit;
    out.seen.clip = at;
    out.seen.position = places * share;
    out.seen.normal = mat3x3f(a.normal, b.normal, c.normal) * share;
    out.seen.tangent = mat3x4f(a.tangent, b.tangent, c.tangent) * share;
    out.seen.color = mat3x4f(a.color, b.color, c.color) * share;
    out.seen.custom = mat3x4f(a.custom, b.custom, c.custom) * share;
    out.seen.uv = uvs * share;
    out.seen.row = vec4u(a.instance, a.material, turned_over(instance.flags), instance.layers);
    out.front = sum > 0.0;
    out.cluster = record.y;
    out.share = share;
    out.points = first + vec3u(cluster_words[row.points + corners.x], cluster_words[row.points + corners.y], cluster_words[row.points + corners.z]);
    out.entity = entity;
    out.triangle = triangle;
    return out;
}

fn cluster_tint(value: u32) -> vec3f {
    var x = value * 0x9e3779b1u;
    x = (x ^ (x >> 15u)) * 0x85ebca77u;
    x = x ^ (x >> 13u);
    let hue = f32(x & 1023u) / 1023.0;
    let light = 0.55 + 0.4 * f32((x >> 10u) & 255u) / 255.0;
    let wave = clamp(abs(fract(hue + vec3f(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, vec3f(0.0), vec3f(1.0));
    return mix(vec3f(1.0), wave, 0.75) * light;
}

struct ClusterCorner {
    @builtin(position) clip: vec4f,
}

@vertex
fn cluster_vertex(@builtin(vertex_index) index: u32, @builtin(instance_index) slot: u32) -> ClusterCorner {
    let corner = screen_corner(index);
    return ClusterCorner(vec4f(corner.xy, f32(slot + 1u) / 4096.0, 1.0));
}

#if MOTIONS
fn cluster_motion(hit: ClusterHit) -> vec2f {
    var last = last_places[hit.entity];
    if last.layers == 0u || last.mesh != instances[hit.entity].mesh {
        last = instances[hit.entity];
    }
    let local = read_position(hit.points.x) * hit.share.x + read_position(hit.points.y) * hit.share.y + read_position(hit.points.z) * hit.share.z;
    let now = view.world_to_clip * vec4f(hit.seen.position, 1.0);
    let before = cluster_view.last_view_to_clip * cluster_view.last_world_to_view * vec4f(instance_point(last, local), 1.0);
    if before.w <= 0.0 {
        return vec2f(0.0);
    }
    let step = (now.xy / now.w - view.jitter) - (before.xy / before.w - view.previous_jitter);
    return step * vec2f(0.5, -0.5);
}
#endif

#if NORMALS || MOTIONS
struct ClusterLook {
#if NORMALS
    @location(0) normals: vec4f,
#endif
#if MOTIONS && NORMALS
    @location(1) motion: vec2f,
#endif
#if MOTIONS && !NORMALS
    @location(0) motion: vec2f,
#endif
}

@fragment
fn cluster_fragment(in: ClusterCorner) -> ClusterLook {
    let id = textureLoad(cluster_ids, vec2u(in.clip.xy), 0).r;
    if id == 0u {
        discard;
    }
    let hit = cluster_hit(id, in.clip);
    var out: ClusterLook;
#if NORMALS
    let found = found_surface(surface_in(hit.seen, hit.front));
    out.normals = vec4f(octahedral_of(found.normal), found.roughness, HELD_STANDARD);
#endif
#if MOTIONS
    out.motion = cluster_motion(hit);
#endif
    return out;
}
#endif

#if SURFACES
@fragment
fn cluster_fragment(in: ClusterCorner) -> GBufferOut {
    let id = textureLoad(cluster_ids, vec2u(in.clip.xy), 0).r;
    if id == 0u {
        discard;
    }
    let hit = cluster_hit(id, in.clip);
    let found = found_surface(surface_in(hit.seen, hit.front));
    return held_found(found, cluster_place_dx, cluster_place_dy, in.clip.xy);
}
#endif

#if !NORMALS && !MOTIONS && !SURFACES
#if GUIDES
@fragment
fn cluster_fragment(in: ClusterCorner) -> GuidedOut {
    return guided(cluster_color(in));
}
#else
@fragment
fn cluster_fragment(in: ClusterCorner) -> @location(0) vec4f {
    return cluster_color(in);
}
#endif

fn cluster_color(in: ClusterCorner) -> vec4f {
    let id = textureLoad(cluster_ids, vec2u(in.clip.xy), 0).r;
    if id == 0u {
        discard;
    }
    let hit = cluster_hit(id, in.clip);
#if SHOWS
#if SHOW_CLUSTERS
    let mark = hit.cluster;
#endif
#if SHOW_TRIANGLES
    let mark = hit.cluster * 128u + hit.triangle;
#endif
#if SHOW_LEVELS
    let mark = (cluster_words[hit.cluster + 11u] >> 16u) + 7u;
#endif
    let toward = to_eye(hit.seen.position);
    return painted(vec4f(cluster_tint(mark) * (0.35 + 0.65 * abs(dot(unit(hit.seen.normal), toward))), 1.0));
#else
    return lit_surface(surface_in(hit.seen, hit.front));
#endif
}
#endif
