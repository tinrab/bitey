#import bitey::textures
#import bitey::color_spaces

struct View {
    world_to_clip: mat4x4f,
    clip_to_world: mat4x4f,
    world_to_view: mat4x4f,
    view_to_clip: mat4x4f,
    eye: vec3f,
    near: f32,
    size: vec2f,
    texel: vec2f,
    ambient: vec3f,
    exposure: f32,
    time: f32,
    delta: f32,
    frame: u32,
    layers: u32,
    fog_color: vec3f,
    fog_density: f32,
    fog_falloff: f32,
    fog_start: f32,
    mip_bias: f32,
    sky_reach: f32,
    previous_world_to_clip: mat4x4f,
    jitter: vec2f,
    previous_jitter: vec2f,
    look: u32,
    mode: u32,
    scale: f32,
    height_to_pixels: f32,
    origin: vec3f,
    least_cover: f32,
    up: vec4f,
    back: vec3f,
    plain_layers: u32,
    previous_up: vec3f,
    lit_layers: u32,
    previous_back: vec4f,
}

struct Instance {
    row_x: vec4f,
    row_y: vec4f,
    row_z: vec4f,
    mesh: u32,
    material: u32,
    flags: u32,
    layers: u32,
}

struct MeshRow {
    center: vec3f,
    radius: f32,
    half_size: vec3f,
    first_index: u32,
    indices: u32,
    first_vertex: u32,
    vertices: u32,
    first_skin: u32,
    first_attribute: u32,
    attributes: u32,
    spare_a: u32,
    spare_b: u32,
}

struct MaterialRow {
    color: vec4f,
    emissive: vec3f,
    metallic: f32,
    roughness: f32,
    reflectance: f32,
    normal_scale: f32,
    occlusion: f32,
    transmission: f32,
    cutoff: f32,
    flags: u32,
    kind: u32,
    color_slot: u32,
    normal_slot: u32,
    metallic_roughness_slot: u32,
    emissive_slot: u32,
    occlusion_slot: u32,
    extra: u32,
    layers: u32,
    depth_bias: f32,
}

struct Vertex {
    position: vec3f,
    normal: vec3f,
    uv: vec2f,
    tangent: vec4f,
    color: vec4f,
}

#if BOUND
@group(0) @binding(0) var<uniform> view: View;
#else
@group(0) @binding(0) var<storage, read> view: View;
#endif
@group(0) @binding(1) var<storage, read> instances: array<Instance>;
@group(0) @binding(2) var<storage, read> meshes: array<MeshRow>;
@group(0) @binding(3) var<storage, read> materials: array<MaterialRow>;
@group(0) @binding(4) var<storage, read> material_words: array<u32>;
@group(0) @binding(5) var<storage, read> vertices: array<u32>;
@group(0) @binding(6) var<storage, read> visible: array<u32>;

#import bitey::octahedral
#import bitey::visible

fn entity_at(index: u32) -> u32 {
    return visible[index] & VISIBLE_INDEX;
}

fn instance_at(index: u32) -> Instance {
    return instances[entity_at(index)];
}

fn fade_at(index: u32) -> u32 {
    return visible[index] >> 26u;
}

fn instance_point(row: Instance, p: vec3f) -> vec3f {
    let at = vec4f(p, 1.0);
    return vec3f(dot(row.row_x, at), dot(row.row_y, at), dot(row.row_z, at));
}

fn instance_vector(row: Instance, v: vec3f) -> vec3f {
    return vec3f(dot(row.row_x.xyz, v), dot(row.row_y.xyz, v), dot(row.row_z.xyz, v));
}

const INSTANCE_MIRRORED: u32 = 4u;

fn instance_side(row: Instance) -> f32 {
    return select(1.0, -1.0, (row.flags & INSTANCE_MIRRORED) != 0u);
}

const INSTANCE_FACES: u32 = 128u;
const INSTANCE_UPRIGHT: u32 = 256u;

fn shading_flags(material: u32, entity: u32) -> u32 {
    return materials[material].flags | ((instances[entity].flags >> 1u) & 256u);
}

fn instance_faced(row: Instance, up: vec3f, back: vec3f) -> Instance {
    if (row.flags & (INSTANCE_FACES | INSTANCE_UPRIGHT)) == 0u {
        return row;
    }
    var above = up;
    var toward = back;
    if (row.flags & INSTANCE_UPRIGHT) != 0u {
        above = vec3f(0.0, 1.0, 0.0);
        let level = back.xz - up.xz * back.y;
        toward = normalize(vec3f(level.x, 0.0, level.y + 0.000001));
    }
    let size = vec3f(
        length(vec3f(row.row_x.x, row.row_y.x, row.row_z.x)) * instance_side(row),
        length(vec3f(row.row_x.y, row.row_y.y, row.row_z.y)),
        length(vec3f(row.row_x.z, row.row_y.z, row.row_z.z)),
    );
    let right = cross(above, toward);
    var out = row;
    out.row_x = vec4f(vec3f(right.x, above.x, toward.x) * size, row.row_x.w);
    out.row_y = vec4f(vec3f(right.y, above.y, toward.y) * size, row.row_y.w);
    out.row_z = vec4f(vec3f(right.z, above.z, toward.z) * size, row.row_z.w);
    return out;
}

fn instance_normal(row: Instance, n: vec3f) -> vec3f {
    let x = vec3f(row.row_x.x, row.row_y.x, row.row_z.x);
    let y = vec3f(row.row_x.y, row.row_y.y, row.row_z.y);
    let z = vec3f(row.row_x.z, row.row_y.z, row.row_z.z);
    let turned = cross(y, z) * n.x + cross(z, x) * n.y + cross(x, y) * n.z;
    let side = select(-1.0, 1.0, dot(x, cross(y, z)) >= 0.0);
    return normalize(turned * side);
}

fn octahedral_of(n: vec3f) -> vec2f {
    let p = n.xy / max(abs(n.x) + abs(n.y) + abs(n.z), 0.000001);
    let folded = (1.0 - abs(p.yx)) * select(vec2f(-1.0), vec2f(1.0), p >= vec2f(0.0));
    return select(p, folded, n.z < 0.0);
}

fn normal_packed(n: vec3f) -> f32 {
    let at = floor((octahedral_of(n) * 0.5 + 0.5) * 63.0 + 0.5);
    return at.x * 64.0 + at.y - 2047.0;
}

fn normal_unpacked(number: f32) -> vec3f {
    let whole = number + 2047.0;
    let x = floor(whole / 64.0);
    return octahedral(vec2f(x, whole - x * 64.0) / 63.0 * 2.0 - 1.0);
}

fn motion_between(now: vec3f, last: vec3f) -> vec2f {
    if now.z <= 0.0 || last.z <= 0.0 {
        return vec2f(0.0);
    }
    let here = now.xy / now.z - view.jitter;
    let there = last.xy / last.z - view.previous_jitter;
    return (here - there) * vec2f(0.5, -0.5);
}

fn read_position(index: u32) -> vec3f {
    let at = index * 8u;
    return vec3f(bitcast<f32>(vertices[at]), bitcast<f32>(vertices[at + 1u]), bitcast<f32>(vertices[at + 2u]));
}

fn read_vertex(index: u32) -> Vertex {
    let at = index * 8u;
    var v: Vertex;
    v.position = read_position(index);
    v.normal = octahedral(unpack2x16snorm(vertices[at + 3u]));
    v.uv = vec2f(bitcast<f32>(vertices[at + 4u]), bitcast<f32>(vertices[at + 5u]));
    v.tangent = read_tangent(vertices[at + 6u]);
    v.color = unpack4x8unorm(vertices[at + 7u]);
    return v;
}

#if CLUSTERS
var<private> cluster_dx: vec2f;
var<private> cluster_dy: vec2f;
var<private> cluster_even_x: bool;
var<private> cluster_even_y: bool;
var<private> cluster_place_dx: vec3f;
var<private> cluster_place_dy: vec3f;

fn place_across(place: vec3f) -> vec3f {
    return cluster_place_dx;
}

fn place_down(place: vec3f) -> vec3f {
    return cluster_place_dy;
}

fn change_across(uv: vec2f) -> vec2f {
    return cluster_dx;
}

fn change_down(uv: vec2f) -> vec2f {
    return cluster_dy;
}

#else
fn place_across(place: vec3f) -> vec3f {
    return dpdx(place);
}

fn place_down(place: vec3f) -> vec3f {
    return dpdy(place);
}

fn change_across(uv: vec2f) -> vec2f {
    return dpdx(uv);
}

fn change_down(uv: vec2f) -> vec2f {
    return dpdy(uv);
}

#endif

const ATTRIBUTE_UV2: u32 = 4103698400u;

fn affine_uv(at: u32, uv: vec2f) -> vec2f {
    let x = vec2f(bitcast<f32>(material_words[at]), bitcast<f32>(material_words[at + 1u]));
    let y = vec2f(bitcast<f32>(material_words[at + 2u]), bitcast<f32>(material_words[at + 3u]));
    let shift = vec2f(bitcast<f32>(material_words[at + 4u]), bitcast<f32>(material_words[at + 5u]));
    return x * uv.x + y * uv.y + shift;
}

fn moves_at(material: u32) -> u32 {
    return materials[material].layers + select(0u, 32u, (materials[material].flags & 128u) != 0u);
}

fn moved_uv(material: u32, uv: vec2f) -> vec2f {
    if (materials[material].flags & 0x20000000u) == 0u {
        return uv;
    }
    return affine_uv(moves_at(material), uv);
}

fn placed_uv(material: u32, role: u32, uv: vec2f) -> vec2f {
    if (materials[material].flags & 0x40000000u) == 0u {
        return uv;
    }
    let place = moves_at(material) + 12u;
    let placed = material_words[place];
    let bit = 1u << role;
    if (placed & bit) == 0u {
        return uv;
    }
    return affine_uv(place + 2u + countOneBits(placed & (bit - 1u)) * 6u, uv);
}

fn mesh_attribute(mesh: u32, index: u32, key: u32) -> vec4f {
    let first = meshes[mesh].first_attribute;
    let count = meshes[mesh].attributes;
    for (var i = 0u; i < count; i += 1u) {
        let entry = first + i * 4u;
        if vertices[entry] != key {
            continue;
        }
        let width = vertices[entry + 1u];
        let at = vertices[entry + 2u] + index * width;
        var out = vec4f(0.0);
        for (var k = 0u; k < min(width, 4u); k += 1u) {
            out[k] = bitcast<f32>(vertices[at + k]);
        }
        return out;
    }
    return vec4f(0.0);
}

fn world_at(uv: vec2f, depth: f32) -> vec3f {
    let clip = vec4f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, depth, 1.0);
    let p = view.clip_to_world * clip;
    return p.xyz / p.w;
}

fn screen_corner(index: u32) -> vec4f {
    let uv = vec2f(f32(index & 2u), f32((index << 1u) & 2u));
    return vec4f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
}

fn whole_position(position: vec3f) -> vec3f {
    return position + view.origin;
}

const MODE_SNAP: u32 = 4096u;
const MODE_PAINTED: u32 = 8192u;
const MODE_OKLAB: u32 = 16384u;
const MODE_MIRRORED: u32 = 32768u;

fn stored_exposure() -> f32 {
    if (view.mode & (MODE_PAINTED | MODE_OKLAB)) != 0u {
        return 1.0;
    }
    return max(view.exposure * select(1.0, view.up.w, view.up.w > 0.0), 0.0000000001);
}

fn stored_before() -> f32 {
    if (view.mode & (MODE_PAINTED | MODE_OKLAB)) != 0u {
        return 1.0;
    }
    return max(view.previous_back.w, 0.0000000001);
}

fn painted_light(color: vec3f) -> vec3f {
    if (view.mode & MODE_OKLAB) != 0u {
        return to_oklab(color);
    }
    return to_srgb(color);
}

fn painted_film(film: vec3f) -> vec3f {
    if (view.mode & MODE_OKLAB) != 0u {
        return vec3f(pow(max(dot(film, vec3f(0.2126, 0.7152, 0.0722)), 0.0), 1.0 / 3.0));
    }
    if (view.mode & MODE_PAINTED) != 0u {
        return to_srgb(film);
    }
    return film;
}

fn painted(color: vec4f) -> vec4f {
    if (view.mode & (MODE_PAINTED | MODE_OKLAB)) == 0u {
        return vec4f(color.rgb * stored_exposure(), color.a);
    }
    if color.a <= 0.0001 {
        return vec4f(painted_light(color.rgb), color.a);
    }
    return vec4f(painted_light(color.rgb / color.a) * color.a, color.a);
}

fn turned_over(flags: u32) -> u32 {
    return (flags & INSTANCE_MIRRORED) ^ select(0u, INSTANCE_MIRRORED, (view.mode & MODE_MIRRORED) != 0u);
}

fn pixel_snaps() -> bool {
    return (view.mode & MODE_SNAP) != 0u;
}

fn pixel_shift(clip: vec4f) -> vec4f {
    let place = (clip.xy / clip.w * 0.5 + 0.5) * view.size;
    return vec4f((floor(place + 0.5) - place) * view.texel * 2.0 * clip.w, 0.0, 0.0);
}
