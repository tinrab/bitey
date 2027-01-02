#import bitey::core
#import bitey::pbr

struct VertexIn {
    position: vec3f,
    index: u32,
    normal: vec3f,
    instance: u32,
    local: vec3f,
    material: u32,
    tangent: vec4f,
    color: vec4f,
    custom: vec4f,
    uv: vec2f,
    uv2: vec2f,
    time: f32,
}

struct SurfaceIn {
    position: vec3f,
    depth: f32,
    normal: vec3f,
    instance: u32,
    face_normal: vec3f,
    material: u32,
    view: vec3f,
    front: bool,
    tangent: vec4f,
    color: vec4f,
    custom: vec4f,
    uv: vec2f,
    pixel: vec2f,
    layers: u32,
    uv2: vec2f,
}

const MATERIAL_MASK: u32 = 1u;
const MATERIAL_UNLIT: u32 = 2u;
const MATERIAL_DOUBLE_SIDED: u32 = 4u;
const MATERIAL_PREMULTIPLIED: u32 = 8u;
const MATERIAL_ADD: u32 = 16u;
const MATERIAL_ALPHA: u32 = 32u;
const MATERIAL_MULTIPLY: u32 = 64u;
const MATERIAL_LAYERED: u32 = 128u;
const MATERIAL_NO_SHADOWS: u32 = 256u;
const MATERIAL_NO_FOG: u32 = 512u;
const MATERIAL_FLIP_NORMALS: u32 = 1024u;
const MATERIAL_MOVED: u32 = 0x20000000u;
const MATERIAL_PLACED: u32 = 0x40000000u;
const LAYER_COUNT: u32 = 32u;
const MOVE_WORDS: u32 = 12u;
const MATERIAL_COLOR_UV2: u32 = 0x01000000u;
const MATERIAL_NORMAL_UV2: u32 = 0x02000000u;
const MATERIAL_METALLIC_ROUGHNESS_UV2: u32 = 0x04000000u;
const MATERIAL_EMISSIVE_UV2: u32 = 0x08000000u;
const MATERIAL_OCCLUSION_UV2: u32 = 0x10000000u;
const ROLE_COLOR: u32 = 0u;
const ROLE_NORMAL: u32 = 1u;
const ROLE_METALLIC_ROUGHNESS: u32 = 2u;
const ROLE_EMISSIVE: u32 = 3u;
const ROLE_OCCLUSION: u32 = 4u;
const ROLE_TRANSMISSION: u32 = 5u;
const ROLE_THICKNESS: u32 = 6u;
const ROLE_CLEARCOAT: u32 = 7u;
const ROLE_CLEARCOAT_ROUGHNESS: u32 = 8u;
const ROLE_CLEARCOAT_NORMAL: u32 = 9u;
const ROLE_ANISOTROPY: u32 = 10u;
const ROLE_SPECULAR: u32 = 11u;
const ROLE_SPECULAR_TINT: u32 = 12u;
const ROLE_THROUGH: u32 = 13u;
const ROLE_THROUGH_TINT: u32 = 14u;
const ROLE_HEIGHT: u32 = 15u;

struct Spot {
    uv: vec2f,
    across: vec2f,
    down: vec2f,
}

#if LAYERS || PLACES
var<private> uv_across: vec2f;
var<private> uv_down: vec2f;

fn spot_of(in: SurfaceIn, role: u32, uv: vec2f) -> Spot {
    var out = Spot(uv, uv_across, uv_down);
#if PLACES
    let flags = materials[in.material].flags;
    if (flags & MATERIAL_PLACED) == 0u {
        return out;
    }
    let place = materials[in.material].layers + MOVE_WORDS + select(0u, LAYER_COUNT, (flags & MATERIAL_LAYERED) != 0u);
    let placed = material_words[place];
    let bit = 1u << role;
#if UV2
    if (material_words[place + 1u] & bit) != 0u {
        out = Spot(in.uv2, uv2_across, uv2_down);
    }
#endif
    if (placed & bit) != 0u {
        let at = place + 2u + countOneBits(placed & (bit - 1u)) * 6u;
        let origin = affine_uv(at, vec2f(0.0));
        out.uv = affine_uv(at, out.uv);
        out.across = affine_uv(at, out.across) - origin;
        out.down = affine_uv(at, out.down) - origin;
    }
#endif
    return out;
}

fn spot_image(slot: u32, spot: Spot) -> vec4f {
    let share = exp2(view.mip_bias);
    return texture_color_grad(slot, spot.uv, spot.across * share, spot.down * share);
}
#endif

#if UV2
var<private> uv2_across: vec2f;
var<private> uv2_down: vec2f;
#endif

fn moved_vertex(vertex: VertexIn) -> VertexIn {
    var in = vertex;
#if UV2
    in.uv2 = vertex_attribute(in, ATTRIBUTE_UV2).xy;
#endif
    let flags = materials[in.material].flags;
    if (flags & MATERIAL_MOVED) != 0u {
        let at = moves_at(in.material);
        in.uv = affine_uv(at, in.uv);
#if UV2
        in.uv2 = affine_uv(at + 6u, in.uv2);
#endif
        let down = vec2f(bitcast<f32>(material_words[at + 1u]), bitcast<f32>(material_words[at + 3u]));
        let area = bitcast<f32>(material_words[at]) * down.y - down.x * bitcast<f32>(material_words[at + 2u]);
        let side = select(1.0, -1.0, area < 0.0);
        let bitangent = cross(in.normal, in.tangent.xyz) * in.tangent.w;
        in.tangent = vec4f((in.tangent.xyz * down.y + bitangent * down.x) * side, in.tangent.w * side);
    }
    return in;
}

fn vertex_attribute(in: VertexIn, key: u32) -> vec4f {
    return mesh_attribute(instances[in.instance].mesh, in.index, key);
}

fn tangent_normal(normal: vec3f, tangent: vec4f, sampled: vec3f, scale: f32) -> vec3f {
    if dot(tangent.xyz, tangent.xyz) < 0.000001 {
        return normal;
    }
    let flat = sampled.xy * 2.0 - 1.0;
    let up = sqrt(saturate(1.0 - dot(flat, flat)));
    let bitangent = cross(normal, tangent.xyz) * tangent.w;
    return normalize(tangent.xyz * (flat.x * scale) + bitangent * (flat.y * scale) + normal * max(up, 0.001));
}

fn mapped_normal(in: SurfaceIn, sampled: vec3f, scale: f32) -> vec3f {
    return tangent_normal(in.normal, in.tangent, sampled, scale);
}

fn turned_normal(flags: u32, sampled: vec3f) -> vec3f {
    if (flags & MATERIAL_FLIP_NORMALS) != 0u {
        return vec3f(sampled.x, 1.0 - sampled.y, sampled.z);
    }
    return sampled;
}

fn instance_size(index: u32) -> vec3f {
    let instance = instances[index];
    let x = length(vec3f(instance.row_x.x, instance.row_y.x, instance.row_z.x));
    let y = length(vec3f(instance.row_x.y, instance.row_y.y, instance.row_z.y));
    let z = length(vec3f(instance.row_x.z, instance.row_y.z, instance.row_z.z));
    return vec3f(x, y, z);
}

fn instance_thickness(index: u32) -> f32 {
    let size = meshes[instances[index].mesh].half_size * instance_size(index);
    return 2.0 * min(size.x, min(size.y, size.z));
}

#if LAYERS
const LAYER_CLEARCOAT: u32 = 0u;
const LAYER_CLEARCOAT_ROUGHNESS: u32 = 1u;
const LAYER_CLEARCOAT_BUMPS: u32 = 2u;
const LAYER_CLEARCOAT_SLOT: u32 = 3u;
const LAYER_CLEARCOAT_ROUGHNESS_SLOT: u32 = 4u;
const LAYER_CLEARCOAT_NORMAL_SLOT: u32 = 5u;
const LAYER_ANISOTROPY: u32 = 6u;
const LAYER_TURN: u32 = 7u;
const LAYER_ANISOTROPY_SLOT: u32 = 9u;
const LAYER_HEIGHT: u32 = 10u;
const LAYER_HEIGHT_STEPS: u32 = 11u;
const HEIGHT_OCCLUSION: u32 = 0x80000000u;
const LAYER_HEIGHT_SLOT: u32 = 12u;
const LAYER_SPECULAR: u32 = 13u;
const LAYER_SPECULAR_SLOT: u32 = 16u;
const LAYER_SPECULAR_TINT_SLOT: u32 = 17u;
const LAYER_IOR: u32 = 18u;
const LAYER_THICKNESS: u32 = 19u;
const LAYER_ABSORPTION: u32 = 20u;
const LAYER_DISPERSION: u32 = 23u;
const LAYER_TRANSMISSION_SLOT: u32 = 24u;
const LAYER_THICKNESS_SLOT: u32 = 25u;
const LAYER_THROUGH: u32 = 26u;
const LAYER_THROUGH_TINT: u32 = 27u;
const LAYER_THROUGH_SLOT: u32 = 30u;
const LAYER_THROUGH_TINT_SLOT: u32 = 31u;

fn layer_value(at: u32, k: u32) -> f32 {
    return bitcast<f32>(material_words[at + k]);
}

fn layer_color(at: u32, k: u32) -> vec3f {
    return vec3f(layer_value(at, k), layer_value(at, k + 1u), layer_value(at, k + 2u));
}

fn layer_image(in: SurfaceIn, role: u32, at: u32, k: u32, uv: vec2f) -> vec4f {
    let slot = material_words[at + k];
    if slot == 0u {
        return vec4f(1.0);
    }
    let spot = spot_of(in, role, uv);
    return spot_image(slot, spot);
}

fn height_below(slot: u32, spot: Spot, uv: vec2f) -> f32 {
    return 1.0 - spot_image(slot, Spot(uv, spot.across, spot.down)).r;
}

fn slide_of(in: SurfaceIn, spot: Spot) -> vec3f {
    let across = place_across(in.position);
    let down = place_down(in.position);
    let first = cross(down, in.face_normal);
    let second = cross(in.face_normal, across);
    let area = dot(across, first);
    if abs(area) < 1.0e-20 {
        return vec3f(0.0);
    }
    let to_u = (first * spot.across.x + second * spot.down.x) / area;
    let to_v = (first * spot.across.y + second * spot.down.y) / area;
    return vec3f(dot(to_u, in.view), dot(to_v, in.view), 1.0 / max(length(to_u), 1.0e-6));
}

fn sunken_uv(in: SurfaceIn, at: u32) -> vec2f {
    let deep = layer_value(at, LAYER_HEIGHT);
    if deep <= 0.0 {
        return in.uv;
    }
    let spot = spot_of(in, ROLE_HEIGHT, in.uv);
    let there = slide_of(in, spot);
    if there.z <= 0.0 {
        return in.uv;
    }
    let away = max(dot(in.view, in.face_normal), 0.05);
    let depth = -deep * there.z / away;
    let shift = there.xy * depth;
    let slot = material_words[at + LAYER_HEIGHT_SLOT];
    let way = material_words[at + LAYER_HEIGHT_STEPS];
    let most = f32(way & 0xffffu);
    let steps = max(ceil(mix(most, most * 0.35, away)), 1.0);
    var low = 0.0;
    var high = 1.0;
    for (var i = 1.0; i <= steps; i += 1.0) {
        high = i / steps;
        if high >= height_below(slot, spot, spot.uv + shift * high) {
            break;
        }
        low = high;
    }
    if (way & HEIGHT_OCCLUSION) != 0u {
        let before = max(height_below(slot, spot, spot.uv + shift * low) - low, 0.0);
        let after = max(high - height_below(slot, spot, spot.uv + shift * high), 0.0);
        high = mix(low, high, before / max(before + after, 0.00001));
    }
    let halvings = select(6u, 0u, (way & HEIGHT_OCCLUSION) != 0u);
    for (var i = 0u; i < halvings; i += 1u) {
        let middle = (low + high) * 0.5;
        if middle >= height_below(slot, spot, spot.uv + shift * middle) {
            high = middle;
        } else {
            low = middle;
        }
    }
#if PLACES
    return in.uv + slide_of(in, Spot(in.uv, uv_across, uv_down)).xy * depth * high;
#else
    return in.uv + shift * high;
#endif
}

fn grain_of(in: SurfaceIn, normal: vec3f, turn: vec2f) -> vec3f {
    let flat = in.tangent.xyz - normal * dot(in.tangent.xyz, normal);
    let squared = dot(flat, flat);
    if squared < 0.000001 {
        let other = select(vec3f(1.0, 0.0, 0.0), vec3f(0.0, 1.0, 0.0), abs(normal.x) > 0.7);
        return normalize(cross(other, normal));
    }
    let tangent = flat * inverseSqrt(squared);
    let bitangent = cross(normal, tangent) * in.tangent.w;
    return normalize(tangent * turn.x + bitangent * turn.y);
}

fn add_layers(in: SurfaceIn, row: MaterialRow, uv: vec2f, surface: Surface) -> Surface {
    var out = surface;
    let at = row.layers;
    out.specular_tint = layer_color(at, LAYER_SPECULAR) * layer_image(in, ROLE_SPECULAR_TINT, at, LAYER_SPECULAR_TINT_SLOT, uv).rgb * layer_image(in, ROLE_SPECULAR, at, LAYER_SPECULAR_SLOT, uv).a;
    if row.transmission > 0.0 {
        out.ior = layer_value(at, LAYER_IOR);
        out.dispersion = layer_value(at, LAYER_DISPERSION);
        out.absorption = layer_color(at, LAYER_ABSORPTION);
        out.transmission *= layer_image(in, ROLE_TRANSMISSION, at, LAYER_TRANSMISSION_SLOT, uv).r;
        let thickness = layer_value(at, LAYER_THICKNESS);
        if thickness >= 0.0 {
            out.thickness = thickness * dot(instance_size(in.instance), vec3f(1.0 / 3.0));
        }
        out.thickness *= layer_image(in, ROLE_THICKNESS, at, LAYER_THICKNESS_SLOT, uv).g;
    }
    out.clearcoat = saturate(layer_value(at, LAYER_CLEARCOAT));
    if out.clearcoat > 0.0 {
        out.clearcoat *= layer_image(in, ROLE_CLEARCOAT, at, LAYER_CLEARCOAT_SLOT, uv).r;
        out.clearcoat_roughness = layer_value(at, LAYER_CLEARCOAT_ROUGHNESS) * layer_image(in, ROLE_CLEARCOAT_ROUGHNESS, at, LAYER_CLEARCOAT_ROUGHNESS_SLOT, uv).g;
        let bumps = material_words[at + LAYER_CLEARCOAT_NORMAL_SLOT];
        if bumps > 1u {
            let sampled = turned_normal(row.flags, layer_image(in, ROLE_CLEARCOAT_NORMAL, at, LAYER_CLEARCOAT_NORMAL_SLOT, uv).xyz);
            out.clearcoat_normal = placed_normal(in, ROLE_CLEARCOAT_NORMAL, uv, sampled, layer_value(at, LAYER_CLEARCOAT_BUMPS));
        }
    }
    out.anisotropy = layer_value(at, LAYER_ANISOTROPY);
    if out.anisotropy != 0.0 {
        var turn = vec2f(layer_value(at, LAYER_TURN), layer_value(at, LAYER_TURN + 1u));
        if material_words[at + LAYER_ANISOTROPY_SLOT] != 0u {
            let packed = layer_image(in, ROLE_ANISOTROPY, at, LAYER_ANISOTROPY_SLOT, uv).rgb;
            let way = packed.rg * 2.0 - 1.0;
            turn = vec2f(turn.x * way.x - turn.y * way.y, turn.y * way.x + turn.x * way.y);
            out.anisotropy *= packed.b;
        }
        if out.anisotropy < 0.0 {
            turn = vec2f(-turn.y, turn.x);
            out.anisotropy = -out.anisotropy;
        }
        out.anisotropy = min(out.anisotropy, 1.0);
        out.grain = grain_of(in, out.normal, turn);
    }
    out.through = saturate(layer_value(at, LAYER_THROUGH));
    if out.through > 0.0 {
        out.through *= layer_image(in, ROLE_THROUGH, at, LAYER_THROUGH_SLOT, uv).a;
        out.through_tint = layer_color(at, LAYER_THROUGH_TINT) * layer_image(in, ROLE_THROUGH_TINT, at, LAYER_THROUGH_TINT_SLOT, uv).rgb;
    }
    return out;
}
#endif

fn surface_image(slot: u32, uv: vec2f) -> vec4f {
#if LAYERS
    let share = exp2(view.mip_bias);
    return texture_color_grad(slot, uv, uv_across * share, uv_down * share);
#else
    let across = change_across(uv);
    let down = change_down(uv);
    if view.mip_bias < 0.0 {
        let share = exp2(view.mip_bias);
        return texture_color_grad(slot, uv, across * share, down * share);
    }
    return texture_color(slot, uv);
#endif
}

fn picked_image(in: SurfaceIn, flags: u32, second: u32, slot: u32, uv: vec2f) -> vec4f {
#if PLACES
    let spot = spot_of(in, countTrailingZeros(second) - 24u, uv);
    return spot_image(slot, spot);
#else
#if UV2
    if (flags & second) != 0u {
        return texture_color_grad(slot, in.uv2, uv2_across, uv2_down);
    }
#endif
    return surface_image(slot, uv);
#endif
}

fn surface_uv(in: SurfaceIn, row: MaterialRow) -> vec2f {
#if UV2
    uv2_across = dpdx(in.uv2);
    uv2_down = dpdy(in.uv2);
#endif
#if LAYERS || PLACES
    uv_across = change_across(in.uv);
    uv_down = change_down(in.uv);
#endif
#if LAYERS
#if !SHADOW
    if (row.flags & MATERIAL_LAYERED) != 0u {
        return sunken_uv(in, row.layers);
    }
#endif
#endif
    return in.uv;
}

#if UV2 || PLACES
fn normal_along(in: SurfaceIn, uv_x: vec2f, uv_y: vec2f, sampled: vec3f, scale: f32) -> vec3f {
    let across = dpdx(in.position);
    let down = dpdy(in.position);
    let along_y = cross(down, in.normal);
    let along_x = cross(in.normal, across);
    let side = select(-1.0, 1.0, dot(across, along_y) > 0.0);
    let tangent = (along_y * uv_x.x + along_x * uv_y.x) * side;
    let bitangent = (along_y * uv_x.y + along_x * uv_y.y) * side;
    let size = max(dot(tangent, tangent), dot(bitangent, bitangent));
    if size <= 0.0 {
        return in.normal;
    }
    let flat = (sampled.xy * 2.0 - 1.0) * scale;
    let up = sqrt(saturate(1.0 - dot(flat, flat)));
    return normalize((tangent * flat.x - bitangent * flat.y) * inverseSqrt(size) + in.normal * up);
}
#endif

fn placed_normal(in: SurfaceIn, role: u32, uv: vec2f, sampled: vec3f, scale: f32) -> vec3f {
#if PLACES
    if (materials[in.material].flags & MATERIAL_PLACED) != 0u {
        let spot = spot_of(in, role, uv);
        return normal_along(in, spot.across, spot.down, sampled, scale);
    }
#endif
#if UV2
    if role == ROLE_NORMAL && (materials[in.material].flags & MATERIAL_NORMAL_UV2) != 0u {
        return normal_along(in, uv2_across, uv2_down, sampled, scale);
    }
#endif
    return mapped_normal(in, sampled, scale);
}

fn standard_alpha(in: SurfaceIn) -> f32 {
    let row = materials[in.material];
    return row.color.a * in.color.a * picked_image(in, row.flags, MATERIAL_COLOR_UV2, row.color_slot, surface_uv(in, row)).a;
}

fn standard_surface(in: SurfaceIn) -> Surface {
    let row = materials[in.material];
    let uv = surface_uv(in, row);
    var out = blank_surface();
    out.position = in.position;
    out.depth = in.depth;
    out.view = in.view;
    out.face_normal = in.face_normal;
    out.pixel = in.pixel;
    out.uv = uv;
    out.instance = in.instance;
    out.material = in.material;
    out.flags = shading_flags(in.material, in.instance);
    let color = row.color * in.color * picked_image(in, row.flags, MATERIAL_COLOR_UV2, row.color_slot, uv);
    out.color = color.rgb;
    out.alpha = color.a;
    out.normal = in.normal;
    out.clearcoat_normal = in.normal;
    out.emissive = row.emissive * picked_image(in, row.flags, MATERIAL_EMISSIVE_UV2, row.emissive_slot, uv).rgb;
    let steady = f32((row.flags >> 16u) & 255u) / 255.0;
    out.emissive *= mix(1.0, 1.0 / max(view.exposure * select(1.0, view.up.w, view.up.w > 0.0), 0.000001), steady);
    out.reflectance = row.reflectance;
    out.transmission = row.transmission;
    if row.transmission > 0.0 {
        out.thickness = instance_thickness(in.instance);
    }
    out.metallic = row.metallic;
    out.roughness = row.roughness;
    if (row.flags & MATERIAL_UNLIT) == 0u {
        if row.metallic_roughness_slot != 0u {
            let packed = picked_image(in, row.flags, MATERIAL_METALLIC_ROUGHNESS_UV2, row.metallic_roughness_slot, uv);
            out.metallic *= packed.b;
            out.roughness *= packed.g;
        }
        if row.occlusion_slot != 0u {
            out.occlusion = 1.0 + row.occlusion * (picked_image(in, row.flags, MATERIAL_OCCLUSION_UV2, row.occlusion_slot, uv).r - 1.0);
        }
        if row.normal_slot > 1u {
            let sampled = turned_normal(row.flags, picked_image(in, row.flags, MATERIAL_NORMAL_UV2, row.normal_slot, uv).xyz);
            out.normal = placed_normal(in, ROLE_NORMAL, uv, sampled, row.normal_scale);
        }
#if LAYERS
        if (row.flags & MATERIAL_LAYERED) != 0u {
            out = add_layers(in, row, uv, out);
        }
#endif
    }
    return out;
}
