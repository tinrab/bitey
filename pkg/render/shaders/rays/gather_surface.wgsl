#import bitey::rays::lamps
#import bitey::pbr

const GLASS_NONE: u32 = 0u;
const GLASS_THICK: u32 = 1u;
const GLASS_THIN: u32 = 2u;
const PLACED_WORDS: u32 = 0x40000000u;
const LAYERED: u32 = 128u;
const TWO_SIDED: u32 = 4u;
const FLIPPED_GREEN: u32 = 1024u;

struct Met {
    surface: Surface,
    front: bool,
    glass: u32,
    unlit: bool,
    emissive: vec3f,
    area: f32,
    entity: u32,
}

fn met_uv(hit: Hit, role: u32) -> vec2f {
    if role < 5u {
        return ray_uv(hit.entity, hit.vertices, hit.uv, 1u << (24u + role));
    }
    let material = instances[hit.entity].material;
    var second = false;
    if (materials[material].flags & PLACED_WORDS) != 0u {
        second = (material_words[moves_at(material) + 13u] & (1u << role)) != 0u;
    }
    if !second {
        return placed_uv(material, role, moved_uv(material, ray_mix(hit.entity, hit.vertices, hit.uv)));
    }
    let mesh = instances[hit.entity].mesh;
    let at = hit.vertices - meshes[mesh].first_vertex;
    let a = mesh_attribute(mesh, at.x, ATTRIBUTE_UV2).xy;
    let b = mesh_attribute(mesh, at.y, ATTRIBUTE_UV2).xy;
    let c = mesh_attribute(mesh, at.z, ATTRIBUTE_UV2).xy;
    let mixed = a * (1.0 - hit.uv.x - hit.uv.y) + b * hit.uv.x + c * hit.uv.y;
    return placed_uv(material, role, affine_uv(moves_at(material) + 6u, mixed));
}

fn met_image(hit: Hit, role: u32, slot: u32) -> vec4f {
    if slot == 0u {
        return vec4f(1.0);
    }
    return texture_color_at(slot, met_uv(hit, role), 0.0);
}

fn layer_number(at: u32, k: u32) -> f32 {
    return bitcast<f32>(material_words[at + k]);
}

fn layer_tint(at: u32, k: u32) -> vec3f {
    return vec3f(layer_number(at, k), layer_number(at, k + 1u), layer_number(at, k + 2u));
}

fn bumped(normal: vec3f, tangent: vec4f, flags: u32, sampled: vec3f, scale: f32) -> vec3f {
#if BOUND
    return normal;
#else
    if dot(tangent.xyz, tangent.xyz) < 0.000001 {
        return normal;
    }
    var flat = sampled.xy * 2.0 - 1.0;
    if (flags & FLIPPED_GREEN) != 0u {
        flat.y = -flat.y;
    }
    let up = sqrt(saturate(1.0 - dot(flat, flat)));
    let bitangent = cross(normal, tangent.xyz) * tangent.w;
    return normalize(tangent.xyz * (flat.x * scale) + bitangent * (flat.y * scale) + normal * max(up, 0.001));
#endif
}

fn met_front(hit: Hit, direction: vec3f) -> bool {
    let instance = instances[hit.entity];
    let a = read_position(hit.vertices.x);
    let across = instance_vector(instance, read_position(hit.vertices.y) - a);
    let up = instance_vector(instance, read_position(hit.vertices.z) - a);
    return dot(cross(across, up), direction) * instance_side(instance) < 0.0;
}

fn met_surface(hit: Hit, direction: vec3f) -> Met {
    let instance = instances[hit.entity];
    let row = materials[instance.material];
    let a = read_vertex(hit.vertices.x);
    let b = read_vertex(hit.vertices.y);
    let c = read_vertex(hit.vertices.z);
    let w = vec3f(1.0 - hit.uv.x - hit.uv.y, hit.uv);
    var out: Met;
    var s = blank_surface();
    s.position = instance_point(instance, a.position * w.x + b.position * w.y + c.position * w.z);
    s.view = -direction;
    s.instance = hit.entity;
    s.material = instance.material;
    s.flags = row.flags;
    s.layers = instance.layers;
    let across = cross(instance_vector(instance, b.position - a.position), instance_vector(instance, c.position - a.position));
    let twice = length(across);
    out.area = twice * 0.5;
    out.entity = hit.entity;
    out.front = dot(across, direction) * instance_side(instance) < 0.0;
    s.face_normal = across / max(twice, 1.0e-20);
    if dot(s.face_normal, direction) > 0.0 {
        s.face_normal = -s.face_normal;
    }
    let turn = select(-1.0, 1.0, out.front);
    s.normal = instance_normal(instance, a.normal * w.x + b.normal * w.y + c.normal * w.z) * turn;
    var tangent = a.tangent * w.x + b.tangent * w.y + c.tangent * w.z;
    let along = instance_vector(instance, tangent.xyz);
    let size = length(along);
    tangent = select(vec4f(0.0), vec4f(along / max(size, 1.0e-20) * turn, select(-1.0, 1.0, a.tangent.w >= 0.0) * instance_side(instance) * turn), size > 0.000001);
    let color = row.color * (a.color * w.x + b.color * w.y + c.color * w.z) * met_image(hit, 0u, row.color_slot);
    s.color = color.rgb;
    s.alpha = color.a;
    let steady = f32((row.flags >> 16u) & 255u) / 255.0;
    out.emissive = row.emissive * met_image(hit, 3u, row.emissive_slot).rgb * mix(1.0, 1.0 / max(view.exposure, 0.000001), steady);
    out.unlit = (row.flags & RAY_MATERIAL_UNLIT) != 0u;
    s.metallic = row.metallic;
    s.roughness = row.roughness;
    s.reflectance = row.reflectance;
    s.transmission = row.transmission;
    if row.metallic_roughness_slot != 0u {
        let packed = met_image(hit, 2u, row.metallic_roughness_slot);
        s.metallic *= packed.b;
        s.roughness *= packed.g;
    }
    let smooth_normal = s.normal;
    if row.normal_slot > 1u {
        s.normal = bumped(smooth_normal, tangent, row.flags, met_image(hit, 1u, row.normal_slot).xyz, row.normal_scale);
    }
    s.clearcoat_normal = smooth_normal;
    let half_size = meshes[instance.mesh].half_size;
    var thin = min(half_size.x, min(half_size.y, half_size.z)) < 0.0001;
    if (row.flags & LAYERED) != 0u {
        let at = row.layers;
        s.specular_tint = layer_tint(at, 13u) * met_image(hit, 12u, material_words[at + 17u]).rgb * met_image(hit, 11u, material_words[at + 16u]).a;
        if row.transmission > 0.0 {
            s.ior = layer_number(at, 18u);
            s.absorption = layer_tint(at, 20u);
            s.transmission *= met_image(hit, 5u, material_words[at + 24u]).r;
            thin = thin || layer_number(at, 19u) == 0.0;
        }
        s.clearcoat = saturate(layer_number(at, 0u));
        if s.clearcoat > 0.0 {
            s.clearcoat *= met_image(hit, 7u, material_words[at + 3u]).r;
            s.clearcoat_roughness = layer_number(at, 1u) * met_image(hit, 8u, material_words[at + 4u]).g;
            if material_words[at + 5u] > 1u {
                s.clearcoat_normal = bumped(smooth_normal, tangent, row.flags, met_image(hit, 9u, material_words[at + 5u]).xyz, layer_number(at, 2u));
            }
        }
        s.anisotropy = layer_number(at, 6u);
        var way = vec2f(layer_number(at, 7u), layer_number(at, 8u));
        if s.anisotropy != 0.0 {
            if material_words[at + 9u] != 0u {
                let packed = met_image(hit, 10u, material_words[at + 9u]).rgb;
                let more = packed.rg * 2.0 - 1.0;
                way = vec2f(way.x * more.x - way.y * more.y, way.y * more.x + way.x * more.y);
                s.anisotropy *= packed.b;
            }
            if s.anisotropy < 0.0 {
                way = vec2f(-way.y, way.x);
                s.anisotropy = -s.anisotropy;
            }
            s.anisotropy = min(s.anisotropy, 1.0);
        }
        s.through = saturate(layer_number(at, 26u));
        if s.through > 0.0 {
            s.through *= met_image(hit, 13u, material_words[at + 30u]).a;
            s.through_tint = layer_tint(at, 27u) * met_image(hit, 14u, material_words[at + 31u]).rgb;
        }
        s.grain = grain_near(s.normal, tangent, way, s.anisotropy);
    } else {
        s.grain = axes_of(s.normal)[0];
    }
    if dot(s.normal, s.view) <= 0.0 {
        s.normal = s.face_normal;
        s.grain = axes_of(s.normal)[0];
    }
    if dot(s.clearcoat_normal, s.view) <= 0.0 {
        s.clearcoat_normal = s.face_normal;
    }
    if s.transmission > 0.0 && s.metallic < 1.0 {
        out.glass = select(GLASS_THICK, GLASS_THIN, thin);
    }
    out.surface = s;
    return out;
}

fn grain_near(normal: vec3f, tangent: vec4f, way: vec2f, amount: f32) -> vec3f {
    let flat = tangent.xyz - normal * dot(tangent.xyz, normal);
    let squared = dot(flat, flat);
    if amount == 0.0 || squared < 0.000001 {
        return axes_of(normal)[0];
    }
    let along = flat * inverseSqrt(squared);
    return normalize(along * way.x + cross(normal, along) * tangent.w * way.y);
}
