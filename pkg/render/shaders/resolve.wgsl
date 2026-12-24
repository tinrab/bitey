#import bitey::core
#import bitey::gbuffer

@group(3) @binding(0) var held_depth: texture_depth_2d;
@group(3) @binding(1) var held_base: texture_2d<f32>;
@group(3) @binding(2) var held_normals: texture_2d<f32>;
@group(3) @binding(3) var held_owner: texture_2d<u32>;
#if BAKED
@group(3) @binding(4) var held_maps: texture_2d<f32>;
#endif
#if GLOWS && BAKED
@group(3) @binding(5) var held_glow: texture_2d<f32>;
#endif
#if GLOWS && !BAKED
@group(3) @binding(4) var held_glow: texture_2d<f32>;
#endif

@vertex
fn resolve_vertex(@builtin(vertex_index) index: u32, @builtin(instance_index) shading: u32) -> @builtin(position) vec4f {
    var out = screen_corner(index);
    out.z = f32(shading) / 1024.0;
    return out;
}

fn held_by_entity(pixel: vec2f) -> bool {
    return (textureLoad(held_owner, vec2i(pixel), 0).r & HELD_BY_MATERIAL) == 0u;
}

fn held_surface(pixel: vec2f, normals: vec4f) -> Surface {
    let at = vec2i(pixel);
    let seen = held_seen(pixel, textureLoad(held_depth, at, 0));
    let base = textureLoad(held_base, at, 0);
    let packed = textureLoad(held_owner, at, 0).rg;
    let owner = packed.x;
    let material = held_material(owner);
    var out = blank_surface();
    out.position = view.eye + held_world(seen);
    out.depth = -seen.z;
    out.view = held_world(normalize(select(-seen, vec3f(0.0, 0.0, 1.0), view.view_to_clip[3].w != 0.0)));
    out.normal = octahedral(normals.xy);
    out.clearcoat_normal = out.normal;
    out.face_normal = held_face(packed);
    out.color = base.rgb;
    out.reflectance = base.a;
    out.roughness = normals.b;
    out.metallic = held_metallic(packed);
    out.occlusion = held_occlusion(packed);
    out.pixel = pixel;
    out.material = material;
    out.instance = owner & HELD_INDEX;
    out.flags = materials[material].flags;
    out.layers = 0xffffffffu;
    if (owner & HELD_BY_MATERIAL) == 0u {
        out.layers = instances[owner].layers;
        out.flags = shading_flags(material, owner);
    }
#if BAKED
    if (owner & HELD_BY_MATERIAL) == 0u {
        out.baked = textureLoad(held_maps, at, 0);
    }
#endif
#if GLOWS
    out.emissive = textureLoad(held_glow, at, 0).rgb / stored_exposure();
#endif
    return out;
}
