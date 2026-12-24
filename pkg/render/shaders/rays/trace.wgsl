#import bitey::core
#if RAY_HARDWARE
#import bitey::rays::hardware
#else
#import bitey::rays::tree
#endif

struct Hit {
    distance: f32,
    uv: vec2f,
    vertices: vec3u,
    entity: u32,
    front: bool,
    found: bool,
}

struct HitSurface {
    position: vec3f,
    normal: vec3f,
    face_normal: vec3f,
    uv: vec2f,
    color: vec3f,
    emissive: vec3f,
    metallic: f32,
    roughness: f32,
    reflectance: f32,
    entity: u32,
    unlit: bool,
}

const RAY_FAR: f32 = 1.0e20;
const RAY_MATERIAL_MASK: u32 = 1u;
const RAY_MATERIAL_UNLIT: u32 = 2u;
const RAY_MATERIAL_PREMULTIPLIED: u32 = 8u;
const RAY_MATERIAL_ADD: u32 = 16u;
const RAY_MATERIAL_MULTIPLY: u32 = 64u;
const RAY_MATERIAL_FILM: u32 = 88u;
const RAY_MATERIAL_LIT_FILM: u32 = 56u;
const RAY_MATERIAL_BOTH_SIDES: u32 = 4u;
const RAY_MATERIAL_LAYERED: u32 = 128u;
const RAY_COLOR_UV2: u32 = 0x01000000u;
const RAY_METALLIC_ROUGHNESS_UV2: u32 = 0x04000000u;
const RAY_EMISSIVE_UV2: u32 = 0x08000000u;

var<private> ray_luck: f32 = 0.5;
var<private> ray_meets_glass: bool = false;
var<private> ray_meets_films: bool = false;
var<private> ray_finds_films: bool = false;
var<private> ray_tints: bool = false;
var<private> ray_tint: vec3f = vec3f(1.0);
var<private> ray_toward: vec3f = vec3f(0.0);
var<private> ray_layers: u32 = 0u;

fn ray_shown(entity: u32) -> bool {
    return (instances[entity].layers & select(ray_layers, view.layers, ray_layers == 0u)) != 0u;
}

fn ray_mix(entity: u32, corners: vec3u, uv: vec2f) -> vec2f {
    let a = read_uv(corners.x);
    let b = read_uv(corners.y);
    let c = read_uv(corners.z);
    return a * (1.0 - uv.x - uv.y) + b * uv.x + c * uv.y;
}

fn ray_uv(entity: u32, corners: vec3u, uv: vec2f, second: u32) -> vec2f {
    let material = instances[entity].material;
    let role = countTrailingZeros(second) - 24u;
    if (materials[material].flags & second) == 0u {
        return placed_uv(material, role, moved_uv(material, ray_mix(entity, corners, uv)));
    }
    let mesh = instances[entity].mesh;
    let at = corners - meshes[mesh].first_vertex;
    let a = mesh_attribute(mesh, at.x, ATTRIBUTE_UV2).xy;
    let b = mesh_attribute(mesh, at.y, ATTRIBUTE_UV2).xy;
    let c = mesh_attribute(mesh, at.z, ATTRIBUTE_UV2).xy;
    let mixed = a * (1.0 - uv.x - uv.y) + b * uv.x + c * uv.y;
    if (materials[material].flags & 0x20000000u) == 0u {
        return mixed;
    }
    return placed_uv(material, role, affine_uv(moves_at(material) + 6u, mixed));
}

fn read_uv(index: u32) -> vec2f {
    let at = index * 8u;
    return vec2f(bitcast<f32>(vertices[at + 4u]), bitcast<f32>(vertices[at + 5u]));
}

fn ray_leaves(instance: Instance, corners: vec3u) -> bool {
    let a = read_position(corners.x);
    let faces = cross(instance_vector(instance, read_position(corners.y) - a), instance_vector(instance, read_position(corners.z) - a));
    return dot(faces, ray_toward) * instance_side(instance) > 0.0;
}

fn ray_tinted(entity: u32, corners: vec3u, uv: vec2f, color: vec4f) -> bool {
    let instance = instances[entity];
    let row = materials[instance.material];
    if (row.flags & RAY_MATERIAL_ADD) != 0u {
        return true;
    }
    let leaves = ray_leaves(instance, corners);
    let alpha = saturate(color.a);
    if row.transmission <= 0.0 {
        if leaves || (row.flags & RAY_MATERIAL_BOTH_SIDES) != 0u {
            let film = select(vec3f(0.0), saturate(color.rgb), (row.flags & RAY_MATERIAL_MULTIPLY) != 0u);
            ray_tint *= mix(vec3f(1.0), film, alpha);
        }
        return max(ray_tint.r, max(ray_tint.g, ray_tint.b)) > 0.002;
    }
    let half_size = meshes[instance.mesh].half_size;
    let thin = min(half_size.x, min(half_size.y, half_size.z)) < 0.0001 || ((row.flags & RAY_MATERIAL_LAYERED) != 0u && bitcast<f32>(material_words[row.layers + 19u]) == 0.0);
    if !leaves && !(thin && (row.flags & RAY_MATERIAL_BOTH_SIDES) != 0u) {
        return true;
    }
    let weights = vec3f(1.0 - uv.x - uv.y, uv);
    let normal = instance_normal(instance, read_vertex(corners.x).normal * weights.x + read_vertex(corners.y).normal * weights.y + read_vertex(corners.z).normal * weights.z);
    let toward = saturate(abs(dot(normal, ray_toward)));
    let enters = (1.0 - 0.16 * row.reflectance * row.reflectance) * (1.0 - pow(1.0 - toward, 5.0));
    let clear = row.transmission * (1.0 - saturate(row.metallic)) * enters * enters * select(toward, 1.0, thin);
    ray_tint *= mix(vec3f(1.0), saturate(color.rgb) * clear, alpha);
    return max(ray_tint.r, max(ray_tint.g, ray_tint.b)) > 0.002;
}

fn ray_passes(entity: u32, corners: vec3u, uv: vec2f) -> bool {
    let row = materials[instances[entity].material];
    if ray_meets_films && (row.flags & RAY_MATERIAL_FILM) != 0u {
        return false;
    }
    if (row.flags & RAY_MATERIAL_ADD) != 0u && !ray_finds_films {
        return true;
    }
    let a = unpack4x8unorm(vertices[corners.x * 8u + 7u]).a;
    let b = unpack4x8unorm(vertices[corners.y * 8u + 7u]).a;
    let c = unpack4x8unorm(vertices[corners.z * 8u + 7u]).a;
    let shown = a * (1.0 - uv.x - uv.y) + b * uv.x + c * uv.y;
    let painted = texture_color_at(row.color_slot, ray_uv(entity, corners, uv, RAY_COLOR_UV2), 0.0);
    var alpha = row.color.a * shown * painted.a;
    if ray_tints && (row.flags & RAY_MATERIAL_MASK) == 0u {
        return ray_tinted(entity, corners, uv, vec4f(row.color.rgb * painted.rgb, alpha));
    }
    if (row.flags & RAY_MATERIAL_MULTIPLY) != 0u {
        alpha *= 1.0 - saturate(dot(row.color.rgb * painted.rgb, vec3f(0.2126, 0.7152, 0.0722)));
    }
    if (row.flags & RAY_MATERIAL_MASK) != 0u {
        return alpha < row.cutoff;
    }
    if row.transmission <= 0.0 && (row.flags & (RAY_MATERIAL_LIT_FILM | RAY_MATERIAL_MULTIPLY)) != 0u && (row.flags & RAY_MATERIAL_BOTH_SIDES) == 0u && ray_leaves(instances[entity], corners) {
        return true;
    }
    if ray_finds_films && (row.flags & RAY_MATERIAL_LIT_FILM) != 0u {
        return alpha <= 0.01;
    }
    ray_luck = fract(ray_luck + 0.61803398875);
    return alpha * (1.0 - select(row.transmission, 0.0, ray_meets_glass)) <= ray_luck;
}

fn trace_ray(origin: vec3f, direction: vec3f, most: f32) -> Hit {
    ray_toward = direction;
    let seen = ray_walk(origin, direction, most, false);
    return Hit(seen.distance, seen.uv, seen.vertices, seen.entity, seen.front, seen.found);
}

fn trace_any(origin: vec3f, direction: vec3f, most: f32) -> bool {
    ray_toward = direction;
    return ray_walk(origin, direction, most, true).found;
}

fn ray_start(position: vec3f, normal: vec3f) -> vec3f {
    let size = max(max(abs(position.x), abs(position.y)), max(abs(position.z), 1.0));
    return position + normal * (size * 0.00002 + 0.0002);
}

fn sees(position: vec3f, normal: vec3f, target_point: vec3f) -> bool {
    let start = ray_start(position, normal);
    let gap = target_point - start;
    let reach = length(gap);
    if reach < 0.0005 {
        return true;
    }
    return !trace_any(start, gap / reach, reach * 0.999 - 0.0003);
}

fn hit_surface(hit: Hit, direction: vec3f) -> HitSurface {
    let instance = instances[hit.entity];
    let row = materials[instance.material];
    let a = read_vertex(hit.vertices.x);
    let b = read_vertex(hit.vertices.y);
    let c = read_vertex(hit.vertices.z);
    let w = vec3f(1.0 - hit.uv.x - hit.uv.y, hit.uv);
    var out: HitSurface;
    out.position = instance_point(instance, a.position * w.x + b.position * w.y + c.position * w.z);
    let across = instance_vector(instance, b.position - a.position);
    let up = instance_vector(instance, c.position - a.position);
    let flat = cross(across, up);
    out.face_normal = flat / max(length(flat), 1.0e-20);
    if dot(out.face_normal, direction) > 0.0 {
        out.face_normal = -out.face_normal;
    }
    out.normal = instance_normal(instance, a.normal * w.x + b.normal * w.y + c.normal * w.z);
    if dot(out.normal, out.face_normal) < 0.0 {
        out.normal = -out.normal;
    }
    out.uv = ray_uv(hit.entity, hit.vertices, hit.uv, RAY_COLOR_UV2);
    let level = 2.0;
    let color = row.color * (a.color * w.x + b.color * w.y + c.color * w.z) * texture_color_at(row.color_slot, out.uv, level);
    out.color = color.rgb;
    out.emissive = row.emissive * texture_color_at(row.emissive_slot, ray_uv(hit.entity, hit.vertices, hit.uv, RAY_EMISSIVE_UV2), level).rgb;
    out.metallic = row.metallic;
    out.roughness = row.roughness;
    if row.metallic_roughness_slot != 0u {
        let packed = texture_color_at(row.metallic_roughness_slot, ray_uv(hit.entity, hit.vertices, hit.uv, RAY_METALLIC_ROUGHNESS_UV2), level);
        out.metallic *= packed.b;
        out.roughness *= packed.g;
    }
    out.reflectance = row.reflectance;
    out.entity = hit.entity;
    out.unlit = (row.flags & RAY_MATERIAL_UNLIT) != 0u;
    return out;
}
