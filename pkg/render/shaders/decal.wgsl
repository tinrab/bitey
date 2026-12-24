#import bitey::core
#import bitey::pbr
#import bitey::light_rows

struct DecalRow {
    into_x: vec4f,
    into_y: vec4f,
    into_z: vec4f,
    x_axis: vec3f,
    side: f32,
    z_axis: vec3f,
    angle: f32,
    color: vec4f,
    material: u32,
    soft: f32,
    onto: u32,
    spare: u32,
}

const DECAL_MASK: u32 = 1u;
const DECAL_UNLIT: u32 = 2u;
const DECAL_PREMULTIPLIED: u32 = 8u;
const DECAL_ADD: u32 = 16u;
const DECAL_ALPHA: u32 = 32u;
const DECAL_MULTIPLY: u32 = 64u;
const DECAL_BLENDS: u32 = 120u;

fn decal_words(at: u32) -> vec4f {
    return bitcast<vec4f>(light_words[at]);
}

fn decal_over(under: Surface, row: DecalRow, local: vec3f, dx: vec3f, dy: vec3f) -> Surface {
    var out = under;
    let look = materials[row.material];
    let uv = vec2f(local.x + 0.5, 0.5 - local.y);
    let share = exp2(view.mip_bias);
    let step_x = vec2f(dot(row.into_x.xyz, dx), -dot(row.into_y.xyz, dx)) * share;
    let step_y = vec2f(dot(row.into_x.xyz, dy), -dot(row.into_y.xyz, dy)) * share;
    let color = look.color * row.color * texture_color_grad(look.color_slot, uv, step_x, step_y);
    var fade = 1.0;
    if row.angle < 3.14159 {
        let least = cos(max(row.angle, 0.0));
        fade = smoothstep(least, least + (1.0 - least) * 0.25, dot(under.face_normal, row.z_axis));
    }
    if row.soft > 0.0 {
        fade *= saturate((0.5 - abs(local.z)) / (row.soft * 0.5));
    }
    var alpha = color.a * fade;
    if (look.flags & DECAL_MASK) != 0u {
        alpha = select(0.0, fade, color.a >= look.cutoff);
    } else if (look.flags & DECAL_BLENDS) == 0u {
        alpha = row.color.a * fade;
    }
    let premultiplied = (look.flags & DECAL_PREMULTIPLIED) != 0u;
    let shown = color.rgb * select(alpha, fade, premultiplied);
    let glow = look.emissive * texture_color_grad(look.emissive_slot, uv, step_x, step_y).rgb * select(alpha, fade, premultiplied);
    if alpha <= 0.0 && !(premultiplied && fade > 0.0) {
        return out;
    }
    if (look.flags & DECAL_MULTIPLY) != 0u {
        out.color *= mix(vec3f(1.0), color.rgb, alpha);
        return out;
    }
    if (look.flags & DECAL_ADD) != 0u {
        if (look.flags & DECAL_UNLIT) != 0u {
            out.emissive += shown + glow;
        } else {
            out.color += shown;
            out.emissive += glow;
        }
        return out;
    }
    let left = 1.0 - alpha;
    let flags = materials[under.material].flags;
    let covered = under.alpha + (1.0 - under.alpha) * alpha;
    var own = 1.0;
    var ours = 1.0;
    if (flags & DECAL_ALPHA) != 0u {
        own = under.alpha / max(covered, 0.0001);
        ours = 1.0 / max(covered, 0.0001);
    }
    let unlit = (look.flags & DECAL_UNLIT) != 0u && (under.flags & DECAL_UNLIT) == 0u;
    out.color = under.color * left * own + select(shown * ours, vec3f(0.0), unlit);
    out.emissive = under.emissive * left * own + (glow + select(vec3f(0.0), shown, unlit)) * ours;
    out.alpha = covered;
    out.transmission = under.transmission * left;
    out.through = under.through * left;
    out.clearcoat = under.clearcoat * left;
    out.anisotropy = under.anisotropy * left;
    out.specular_tint = mix(under.specular_tint, vec3f(1.0), alpha);
    var metallic = look.metallic;
    var roughness = look.roughness;
    if look.metallic_roughness_slot != 0u {
        let packed = texture_color_grad(look.metallic_roughness_slot, uv, step_x, step_y);
        metallic *= packed.b;
        roughness *= packed.g;
    }
    var occlusion = 1.0;
    if look.occlusion_slot != 0u {
        occlusion = 1.0 + look.occlusion * (texture_color_grad(look.occlusion_slot, uv, step_x, step_y).r - 1.0);
    }
    out.metallic = mix(under.metallic, metallic, alpha);
    out.roughness = mix(under.roughness, roughness, alpha);
    out.reflectance = mix(under.reflectance, look.reflectance, alpha);
    out.occlusion = mix(under.occlusion, occlusion, alpha);
    if look.normal_slot > 1u {
        let bump = texture_color_grad(look.normal_slot, uv, step_x, step_y).xy * 2.0 - 1.0;
        let tangent = normalize(row.x_axis - under.normal * dot(row.x_axis, under.normal));
        let bitangent = cross(under.normal, tangent) * row.side;
        let turned = (tangent * bump.x + bitangent * bump.y) * look.normal_scale + under.normal * max(sqrt(saturate(1.0 - dot(bump, bump))), 0.001);
        out.normal = normalize(mix(under.normal, turned, alpha));
    }
    return out;
}

fn decaled(surface: Surface, dx: vec3f, dy: vec3f) -> Surface {
    var out = surface;
    let cell = light_cell(surface.pixel, light_depth(surface.position));
    let first = cell.first + cell.lights;
    let at = vec4f(surface.position, 1.0);
    for (var i = 0u; i < cell.decals; i += 1u) {
        let index = light_index(first + i);
        let start = light_params.places.z + index * 7u;
        var row: DecalRow;
        row.into_x = decal_words(start);
        row.into_y = decal_words(start + 1u);
        row.into_z = decal_words(start + 2u);
        let local = vec3f(dot(row.into_x, at), dot(row.into_y, at), dot(row.into_z, at));
        if any(abs(local) > vec3f(0.5)) {
            continue;
        }
        let names = light_words[start + 6u];
        if (names.z & surface.layers) == 0u {
            continue;
        }
        let across = decal_words(start + 3u);
        let along = decal_words(start + 4u);
        row.x_axis = across.xyz;
        row.side = across.w;
        row.z_axis = along.xyz;
        row.angle = along.w;
        row.color = decal_words(start + 5u);
        row.material = names.x;
        row.soft = bitcast<f32>(names.y);
        row.onto = names.z;
        out = decal_over(out, row, local, dx, dy);
    }
    return out;
}
