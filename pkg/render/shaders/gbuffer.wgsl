#import bitey::core
#import bitey::pbr

struct GBufferOut {
    @location(0) light: vec4f,
    @location(1) base: vec4f,
    @location(2) normals: vec4f,
    @location(3) owner: vec2u,
}

struct GBufferDepthOut {
    @location(0) light: vec4f,
    @location(1) base: vec4f,
    @location(2) normals: vec4f,
    @location(3) owner: vec2u,
    @builtin(frag_depth) depth: f32,
}

const HELD_BY_MATERIAL: u32 = 0x80000000u;
const HELD_INDEX: u32 = 0x03ffffffu;
const HELD_NOTHING: f32 = 0.0;
const HELD_STANDARD: f32 = 1.0;

fn held_by_instance(surface: Surface, own_light: vec3f, shading: f32) -> GBufferOut {
    var out: GBufferOut;
    out.light = vec4f(own_light * stored_exposure(), 1.0);
    out.base = vec4f(surface.color, surface.reflectance);
    out.normals = vec4f(octahedral_of(surface.normal), surface.roughness, shading);
    let faces = octahedral_of(surface.face_normal) * 0.5 + 0.5;
    out.owner = vec2u(surface.instance & HELD_INDEX, pack4x8unorm(vec4f(surface.metallic, surface.occlusion, faces)));
    return out;
}

fn held_by_material(surface: Surface, clip: vec4f) -> GBufferDepthOut {
    let held = held_by_instance(surface, surface.emissive, HELD_STANDARD);
    var out: GBufferDepthOut;
    out.light = held.light;
    out.base = held.base;
    out.normals = held.normals;
    out.owner = vec2u(surface.material | HELD_BY_MATERIAL, held.owner.y);
    out.depth = clip.z / clip.w;
    return out;
}

fn held_metallic(owner: vec2u) -> f32 {
    return unpack4x8unorm(owner.y).x;
}

fn held_occlusion(owner: vec2u) -> f32 {
    return unpack4x8unorm(owner.y).y;
}

fn held_face(owner: vec2u) -> vec3f {
    return octahedral(unpack4x8unorm(owner.y).zw * 2.0 - 1.0);
}

fn held_material(owner: u32) -> u32 {
    if (owner & HELD_BY_MATERIAL) != 0u {
        return owner & HELD_INDEX;
    }
    return instances[owner & HELD_INDEX].material;
}

fn held_seen(pixel: vec2f, depth: f32) -> vec3f {
    let point = vec2f(pixel.x * view.texel.x * 2.0 - 1.0, 1.0 - pixel.y * view.texel.y * 2.0);
    let lens = view.view_to_clip;
    var z = (depth - lens[3].z) / lens[2].z;
    var w = 1.0;
    if lens[3].w == 0.0 {
        w = view.near / max(depth, 0.00000001);
        z = -w;
    }
    return vec3f((point.x * w - lens[2].x * z - lens[3].x) / lens[0].x, (point.y * w - lens[2].y * z - lens[3].y) / lens[1].y, z);
}

fn held_world(v: vec3f) -> vec3f {
    return vec3f(dot(view.world_to_view[0].xyz, v), dot(view.world_to_view[1].xyz, v), dot(view.world_to_view[2].xyz, v));
}
