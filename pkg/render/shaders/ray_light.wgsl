#import bitey::core
#import bitey::pbr
#import bitey::environment

#if !NARROW
@group(2) @binding(11) var ray_diffuse: texture_2d<f32>;
@group(2) @binding(12) var ray_shine: texture_2d<f32>;
#endif

struct RayShare {
    diffuse: vec3f,
    shine: vec3f,
    found: bool,
}

const RAY_HAS_DIRECT: u32 = 1024u;
const RAY_HAS_INDIRECT: u32 = 2048u;

fn ray_mirrors(roughness: f32) -> bool {
    return roughness * 255.0 < f32((view.mode >> 16u) & 255u);
}

#if NARROW
fn ray_lit() -> bool {
    return false;
}

fn ray_share(pixel: vec2f, depth: f32, normal: vec3f) -> RayShare {
    var out: RayShare;
    return out;
}
#else
fn ray_lit() -> bool {
    return textureDimensions(ray_diffuse).x > 1u;
}

fn ray_share(pixel: vec2f, depth: f32, normal: vec3f) -> RayShare {
    let size = vec2f(textureDimensions(ray_diffuse));
    let spot = pixel * view.texel * size;
    if all(abs(size - view.size) < vec2f(0.5)) {
        let at = vec2u(pixel);
        let diffuse = textureLoad(ray_diffuse, at, 0);
        return RayShare(diffuse.rgb / stored_exposure(), textureLoad(ray_shine, at, 0).rgb / stored_exposure(), diffuse.a > 0.0);
    }
    let base = floor(spot - 0.5);
    let part = spot - 0.5 - base;
    var out: RayShare;
    var whole = 0.0;
    for (var k = 0u; k < 4u; k += 1u) {
        let corner = vec2f(f32(k & 1u), f32(k >> 1u));
        let at = vec2u(clamp(base + corner, vec2f(0.0), size - 1.0));
        let diffuse = textureLoad(ray_diffuse, at, 0);
        if diffuse.a <= 0.0 {
            continue;
        }
        let near = exp(-abs(diffuse.a - depth) / max(depth * 0.01, 0.0001));
        let shine = textureLoad(ray_shine, at, 0);
        let turn = pow(max(dot(normal_unpacked(shine.a), normal), 0.0), 8.0);
        let share = mix(1.0 - part.x, part.x, corner.x) * mix(1.0 - part.y, part.y, corner.y) * near * turn + 0.00001;
        out.diffuse += diffuse.rgb * share;
        out.shine += shine.rgb * share;
        whole += share;
    }
    out.found = whole > 0.0;
    out.diffuse /= (max(whole, 0.0000001) * stored_exposure());
    out.shine /= (max(whole, 0.0000001) * stored_exposure());
    return out;
}
#endif

struct GlassRays {
    mirrored: vec4f,
    behind: vec4f,
}

fn glass_rays(pixel: vec2f, depth: f32) -> GlassRays {
    var out: GlassRays;
#if !NARROW
    let size = vec2f(textureDimensions(screen_reflections));
    if size.x <= 1.0 || textureDimensions(ray_diffuse).x <= 1u {
        return out;
    }
    let spot = pixel * view.texel * size - 0.5;
    let base = floor(spot + 0.001);
    let part = saturate(spot - base);
    var whole = 0.0;
    for (var k = 0u; k < 4u; k += 1u) {
        let corner = vec2f(f32(k & 1u), f32(k >> 1u));
        let at = vec2u(clamp(base + corner, vec2f(0.0), size - 1.0));
        let seen = textureLoad(screen_reflections, at, 0);
        if seen.a <= 0.0 || abs(seen.a - depth) > depth * 0.02 + 0.01 {
            continue;
        }
        let share = mix(1.0 - part.x, part.x, corner.x) * mix(1.0 - part.y, part.y, corner.y) + 0.00001;
        out.mirrored += vec4f(seen.rgb, 1.0) * share;
        out.behind += textureLoad(ray_diffuse, at, 0) * share;
        whole += share;
    }
    if whole > 0.0 {
        out.mirrored = vec4f(out.mirrored.rgb / (whole * stored_exposure()), 1.0);
        out.behind = vec4f(out.behind.rgb / (whole * stored_exposure()), out.behind.a / whole);
    }
#endif
    return out;
}

fn ray_lighting(surface: Surface, brdf: Brdf, light: RayShare) -> vec3f {
    let single = directional_albedo(brdf);
    let shown = light.shine * single * brdf.energy;
    return shown + light.diffuse * brdf.diffuse * (vec3f(1.0) - single) * surface.occlusion;
}
