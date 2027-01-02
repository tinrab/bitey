#import bitey::core
#import bitey::brdf_terms
#import bitey::rays::trace
#import bitey::rays::luck

struct RayParams {
    last_world_to_clip: mat4x4f,
    last_eye: vec3f,
    frame: u32,
    size: vec2u,
    full: vec2u,
    ambient: vec3f,
    sky: f32,
    turn: vec4f,
    flags: u32,
    cell: f32,
    mirror: f32,
    most: f32,
    limit: f32,
    step: u32,
    last_step: u32,
    history: f32,
    backdrop: vec3f,
    beyond: u32,
    lift: f32,
}

@group(2) @binding(0) var<uniform> ray: RayParams;
@group(2) @binding(1) var pixel_depth: texture_depth_2d;
@group(2) @binding(2) var pixel_normals: texture_2d<f32>;
@group(2) @binding(3) var pixel_motion: texture_2d<f32>;

const RAYS_DIRECT: u32 = 1u;
const RAYS_BOUNCE: u32 = 2u;
const RAYS_MIRROR: u32 = 4u;
const RAYS_FRESH: u32 = 8u;
const RAYS_MOTION: u32 = 16u;
const RAYS_FLAT: u32 = 32u;
const RAYS_BARE: u32 = 64u;

struct Pixel {
    position: vec3f,
    depth: f32,
    normal: vec3f,
    roughness: f32,
    eye: vec3f,
    there: bool,
}

fn has(flag: u32) -> bool {
    return (ray.flags & flag) != 0u;
}

fn full_pixel(pixel: vec2u) -> vec2u {
    if all(ray.size == ray.full) {
        return pixel;
    }
    return min(vec2u((vec2f(pixel) + 0.5) * vec2f(ray.full) / vec2f(ray.size)), ray.full - 1u);
}

fn view_forward() -> vec3f {
    return -vec3f(view.world_to_view[0].z, view.world_to_view[1].z, view.world_to_view[2].z);
}

fn pixel_at(pixel: vec2u) -> Pixel {
    var out: Pixel;
    let at = full_pixel(pixel);
    let depth = textureLoad(pixel_depth, at, 0);
    let normals = textureLoad(pixel_normals, at, 0);
    if depth <= 0.0 || normals.a <= 0.0 {
        return out;
    }
    out.there = true;
    out.position = world_at((vec2f(at) + 0.5) / vec2f(ray.full), depth);
    let forward = view_forward();
    out.depth = max(dot(out.position - view.eye, forward), 0.0001);
    out.normal = octahedral(normals.rg);
    out.position += out.normal * ray.lift * select(out.depth, 1.0, has(RAYS_FLAT));
    out.roughness = clamp(normals.b, 0.0, 1.0);
    out.eye = select(normalize(view.eye - out.position), -forward, has(RAYS_FLAT));
    return out;
}

fn half_light(alpha: f32, n_dot_h: f32) -> f32 {
    let a2 = alpha * alpha;
    let d = (n_dot_h * a2 - n_dot_h) * n_dot_h + 1.0;
    return a2 / (3.14159265358979 * d * d);
}

fn shine(p: Pixel, toward: vec3f) -> f32 {
    let n_dot_l = dot(p.normal, toward);
    if n_dot_l <= 0.0 {
        return 0.0;
    }
    let rough = clamp(p.roughness, 0.045, 1.0);
    let alpha = rough * rough;
    let a2 = alpha * alpha;
    let n_dot_v = max(dot(p.normal, p.eye), 0.0001);
    let half_way = normalize(p.eye + toward);
    let n_dot_h = saturate(dot(p.normal, half_way));
    let v = n_dot_l * sqrt((n_dot_v - a2 * n_dot_v) * n_dot_v + a2);
    let l = n_dot_v * sqrt((n_dot_l - a2 * n_dot_l) * n_dot_l + a2);
    return half_light(alpha, n_dot_h) * 0.5 / max(v + l, 0.00001) * n_dot_l;
}

fn shine_whole(p: Pixel) -> f32 {
    let terms = environment_terms(clamp(p.roughness, 0.045, 1.0), max(dot(p.normal, p.eye), 0.0001));
    return max(terms.x + terms.y, 0.05);
}

fn octahedral_word(n: vec3f) -> u32 {
    let sum = abs(n.x) + abs(n.y) + abs(n.z);
    let p = n.xy / max(sum, 0.000001);
    let folded = (vec2f(1.0) - abs(p.yx)) * select(vec2f(-1.0), vec2f(1.0), p >= vec2f(0.0));
    return pack2x16snorm(select(p, folded, n.z < 0.0));
}

fn normal_from(word: u32) -> vec3f {
    return octahedral(unpack2x16snorm(word));
}

fn last_spot(pixel: vec2u, position: vec3f) -> vec2f {
    if has(RAYS_MOTION) {
        let motion = textureLoad(pixel_motion, full_pixel(pixel), 0).rg;
        if all(abs(motion) < vec2f(4.0)) {
            return (vec2f(pixel) + 0.5) - motion * vec2f(ray.size);
        }
    }
    return last_place(position);
}

fn last_place(position: vec3f) -> vec2f {
    let clip = ray.last_world_to_clip * vec4f(position, 1.0);
    if clip.w <= 0.0 {
        return vec2f(-1.0);
    }
    let at = clip.xy / clip.w;
    return vec2f(at.x * 0.5 + 0.5, 0.5 - at.y * 0.5) * vec2f(ray.size);
}
