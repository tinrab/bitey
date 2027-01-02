#import bitey::core
#import bitey::brdf_terms

struct Surface {
    position: vec3f,
    depth: f32,
    normal: vec3f,
    alpha: f32,
    face_normal: vec3f,
    metallic: f32,
    view: vec3f,
    roughness: f32,
    color: vec3f,
    reflectance: f32,
    emissive: vec3f,
    occlusion: f32,
    pixel: vec2f,
    uv: vec2f,
    transmission: f32,
    thickness: f32,
    material: u32,
    instance: u32,
    flags: u32,
    layers: u32,
    specular_tint: vec3f,
    ior: f32,
    absorption: vec3f,
    dispersion: f32,
    clearcoat_normal: vec3f,
    clearcoat: f32,
    grain: vec3f,
    clearcoat_roughness: f32,
    through_tint: vec3f,
    through: f32,
    anisotropy: f32,
    baked: vec4f,
}

struct Brdf {
    diffuse: vec3f,
    alpha: f32,
    f0: vec3f,
    n_dot_v: f32,
    energy: vec3f,
    f90: f32,
    terms: vec2f,
}

const PI: f32 = 3.14159265358979;

fn blank_surface() -> Surface {
    var out: Surface;
    out.normal = vec3f(0.0, 0.0, 1.0);
    out.face_normal = out.normal;
    out.view = out.normal;
    out.alpha = 1.0;
    out.roughness = 0.5;
    out.color = vec3f(1.0);
    out.reflectance = 0.5;
    out.occlusion = 1.0;
    out.specular_tint = vec3f(1.0);
    out.ior = 1.5;
    out.layers = 0xffffffffu;
    out.clearcoat_normal = out.normal;
    out.through_tint = vec3f(1.0);
    return out;
}

fn dielectric_f0(reflectance: f32) -> f32 {
    return 0.16 * reflectance * reflectance;
}

fn brdf_of(surface: Surface) -> Brdf {
    let n_dot_v = max(dot(surface.normal, surface.view), 0.0001);
    return brdf_with(surface, n_dot_v, environment_terms(clamp(surface.roughness, 0.045, 1.0), n_dot_v));
}

fn brdf_with(surface: Surface, n_dot_v: f32, terms: vec2f) -> Brdf {
    var out: Brdf;
    let rough = clamp(surface.roughness, 0.045, 1.0);
    let metallic = saturate(surface.metallic);
    out.alpha = rough * rough;
    let plain = min(dielectric_f0(surface.reflectance) * surface.specular_tint, vec3f(1.0));
    out.f0 = mix(plain, surface.color, metallic);
    out.f90 = saturate(dot(out.f0, vec3f(16.5)));
    out.diffuse = surface.color * (1.0 - metallic) * (1.0 - surface.transmission);
#if LAYERS
    out.diffuse *= 1.0 - surface.through;
    if surface.clearcoat > 0.0 {
        out.f0 = mix(out.f0, under_varnish(out.f0), surface.clearcoat);
    }
#endif
    out.n_dot_v = n_dot_v;
    out.terms = terms;
    out.energy = 1.0 + out.f0 * (1.0 / max(terms.x + terms.y, 0.05) - 1.0);
    return out;
}

fn distribution_ggx(alpha: f32, n_dot_h: f32) -> f32 {
    let a2 = alpha * alpha;
    let d = (n_dot_h * a2 - n_dot_h) * n_dot_h + 1.0;
    return a2 / (PI * d * d);
}

fn visibility_smith(alpha: f32, n_dot_v: f32, n_dot_l: f32) -> f32 {
    let a2 = alpha * alpha;
    let v = n_dot_l * sqrt((n_dot_v - a2 * n_dot_v) * n_dot_v + a2);
    let l = n_dot_v * sqrt((n_dot_l - a2 * n_dot_l) * n_dot_l + a2);
    return 0.5 / max(v + l, 0.00001);
}

fn fresnel(f0: vec3f, f90: f32, cosine: f32) -> vec3f {
    let x = 1.0 - saturate(cosine);
    let x2 = x * x;
    return f0 + (vec3f(f90) - f0) * (x2 * x2 * x);
}

fn diffuse_burley(alpha: f32, n_dot_v: f32, n_dot_l: f32, l_dot_h: f32) -> f32 {
    let grazing = 0.5 + 2.0 * alpha * l_dot_h * l_dot_h;
    let light = 1.0 + (grazing - 1.0) * pow(1.0 - n_dot_l, 5.0);
    let view = 1.0 + (grazing - 1.0) * pow(1.0 - n_dot_v, 5.0);
    return light * view / PI;
}

fn brdf_shaped(brdf: Brdf, shape: f32, n_dot_l: f32, l_dot_h: f32) -> vec3f {
    let f = fresnel(brdf.f0, brdf.f90, l_dot_h);
    let diffuse = brdf.diffuse * (vec3f(1.0) - f) * diffuse_burley(brdf.alpha, brdf.n_dot_v, n_dot_l, l_dot_h);
    return (f * shape * brdf.energy + diffuse) * n_dot_l;
}

fn brdf_direct(brdf: Brdf, normal: vec3f, view: vec3f, to_light: vec3f) -> vec3f {
    let n_dot_l = saturate(dot(normal, to_light));
    if n_dot_l <= 0.0 {
        return vec3f(0.0);
    }
    let sum = view + to_light;
    let half = sum / max(length(sum), 0.0001);
    let shape = distribution_ggx(brdf.alpha, saturate(dot(normal, half))) * visibility_smith(brdf.alpha, brdf.n_dot_v, n_dot_l);
    return brdf_shaped(brdf, shape, n_dot_l, saturate(dot(to_light, half)));
}

#if LAYERS
const VARNISH_F0: f32 = 0.04;

fn under_varnish(f0: vec3f) -> vec3f {
    let root = sqrt(saturate(f0));
    let inner = (vec3f(1.0) - 5.0 * root) / (vec3f(5.0) - root);
    return inner * inner;
}

fn varnish_fresnel(cosine: f32) -> f32 {
    let x = 1.0 - saturate(cosine);
    let x2 = x * x;
    return VARNISH_F0 + (1.0 - VARNISH_F0) * x2 * x2 * x;
}

fn varnish_roughness(surface: Surface) -> f32 {
    return clamp(surface.clearcoat_roughness, 0.045, 1.0);
}

fn stretched_shape(surface: Surface, brdf: Brdf, to_light: vec3f, half: vec3f, n_dot_l: f32) -> f32 {
    let along = surface.grain;
    let across = cross(surface.normal, along);
    let wide = mix(brdf.alpha, 1.0, surface.anisotropy * surface.anisotropy);
    let narrow = brdf.alpha;
    let h = vec3f(dot(along, half) / wide, dot(across, half) / narrow, dot(surface.normal, half));
    let spread = dot(h, h);
    let d = 1.0 / (PI * wide * narrow * spread * spread);
    let v = length(vec3f(dot(along, surface.view) * wide, dot(across, surface.view) * narrow, brdf.n_dot_v));
    let l = length(vec3f(dot(along, to_light) * wide, dot(across, to_light) * narrow, n_dot_l));
    return d * 0.5 / max(n_dot_l * v + brdf.n_dot_v * l, 0.00001);
}

fn wide_shape(alpha: f32, normal: vec3f, view: vec3f, to_light: vec3f, spread: f32) -> f32 {
    let bent = wide_direction(normal, view, to_light, spread);
    let sum = view + bent;
    let half = sum / max(length(sum), 0.0001);
    let shrink = alpha / saturate(alpha + spread * 0.5);
    let n_dot_v = max(dot(normal, view), 0.0001);
    return shrink * shrink * distribution_ggx(alpha, saturate(dot(normal, half))) * visibility_smith(alpha, n_dot_v, max(dot(normal, bent), 0.0001));
}

fn layered_direct(surface: Surface, brdf: Brdf, to_light: vec3f, spread: f32) -> vec3f {
    let facing = dot(surface.normal, to_light);
    let sum = surface.view + to_light;
    let half = sum / max(length(sum), 0.0001);
    let l_dot_h = saturate(dot(to_light, half));
    var total = vec3f(0.0);
    if facing > 0.0 {
        var shape = 0.0;
        if surface.anisotropy > 0.0 {
            let bent = wide_direction(surface.normal, surface.view, to_light, spread);
            let middle = surface.view + bent;
            let shrink = brdf.alpha / saturate(brdf.alpha + spread * 0.5);
            shape = shrink * stretched_shape(surface, brdf, bent, middle / max(length(middle), 0.0001), max(dot(surface.normal, bent), 0.0001));
        } else {
            shape = wide_shape(brdf.alpha, surface.normal, surface.view, to_light, spread);
        }
        total = brdf_shaped(brdf, shape, facing, l_dot_h);
    } else if surface.through > 0.0 {
        total = light_through(surface) * (-facing / PI);
    }
    if surface.clearcoat > 0.0 {
        let share = surface.clearcoat * varnish_fresnel(l_dot_h);
        let rough = varnish_roughness(surface);
        let n_dot_l = saturate(dot(surface.clearcoat_normal, to_light));
        total = total * (1.0 - share) + share * n_dot_l * wide_shape(rough * rough, surface.clearcoat_normal, surface.view, to_light, spread);
    }
    return total;
}

fn light_through(surface: Surface) -> vec3f {
    return surface.through_tint * surface.through * (1.0 - saturate(surface.metallic)) * (1.0 - surface.transmission);
}

fn varnish_albedo(surface: Surface) -> f32 {
    let terms = environment_terms(varnish_roughness(surface), max(dot(surface.clearcoat_normal, surface.view), 0.0001));
    return surface.clearcoat * (VARNISH_F0 * terms.x + terms.y);
}
#endif

fn seen_glow(surface: Surface) -> vec3f {
#if LAYERS
    if surface.clearcoat > 0.0 {
        return surface.emissive * (1.0 - surface.clearcoat * varnish_fresnel(dot(surface.clearcoat_normal, surface.view)));
    }
#endif
    return surface.emissive;
}

fn wide_direction(normal: vec3f, view: vec3f, to_light: vec3f, spread: f32) -> vec3f {
    let mirror = reflect(-view, normal);
    let gap = mirror * dot(mirror, to_light) - to_light;
    return normalize(to_light + gap * saturate(spread / max(length(gap), 0.00001)));
}

fn brdf_wide(brdf: Brdf, normal: vec3f, view: vec3f, to_light: vec3f, spread: f32) -> vec3f {
    let n_dot_l = saturate(dot(normal, to_light));
    if n_dot_l <= 0.0 {
        return vec3f(0.0);
    }
    let middle = view + to_light;
    let l_dot_h = saturate(dot(to_light, middle / max(length(middle), 0.0001)));
    let diffuse = brdf.diffuse * (vec3f(1.0) - fresnel(brdf.f0, brdf.f90, l_dot_h)) * diffuse_burley(brdf.alpha, brdf.n_dot_v, n_dot_l, l_dot_h);
    let bent = wide_direction(normal, view, to_light, spread);
    let sum = view + bent;
    let half = sum / max(length(sum), 0.0001);
    let shrink = brdf.alpha / saturate(brdf.alpha + spread * 0.5);
    let f = fresnel(brdf.f0, brdf.f90, saturate(dot(bent, half)));
    let lobe = distribution_ggx(brdf.alpha, saturate(dot(normal, half))) * visibility_smith(brdf.alpha, brdf.n_dot_v, max(saturate(dot(normal, bent)), 0.0001));
    return (f * lobe * shrink * shrink * brdf.energy + diffuse) * n_dot_l;
}

fn direct_light(surface: Surface, brdf: Brdf, to_light: vec3f, radiance: vec3f) -> vec3f {
    return direct_light_wide(surface, brdf, to_light, radiance, 0.0);
}

fn direct_light_wide(surface: Surface, brdf: Brdf, to_light: vec3f, radiance: vec3f, spread: f32) -> vec3f {
#if LAYERS
    return layered_direct(surface, brdf, to_light, spread) * radiance;
#else
    if spread <= 0.0 {
        return brdf_direct(brdf, surface.normal, surface.view, to_light) * radiance;
    }
    return brdf_wide(brdf, surface.normal, surface.view, to_light, spread) * radiance;
#endif
}

fn specular_occlusion(n_dot_v: f32, occlusion: f32, alpha: f32) -> f32 {
    return saturate(pow(n_dot_v + occlusion, exp2(-16.0 * alpha - 1.0)) - 1.0 + occlusion);
}

fn directional_albedo(brdf: Brdf) -> vec3f {
    return brdf.f0 * brdf.terms.x + brdf.f90 * brdf.terms.y;
}

struct Albedos {
    diffuse: vec3f,
    specular: vec3f,
}

fn albedos_of(brdf: Brdf) -> Albedos {
    let single = directional_albedo(brdf);
    return Albedos(saturate(brdf.diffuse * (vec3f(1.0) - single)), saturate(single * brdf.energy));
}

fn ambient_light(surface: Surface, brdf: Brdf, irradiance: vec3f, reflected: vec3f) -> vec3f {
    let single = directional_albedo(brdf);
    let specular = reflected * single * brdf.energy * specular_occlusion(brdf.n_dot_v, surface.occlusion, brdf.alpha);
    let diffuse = irradiance * brdf.diffuse * (vec3f(1.0) - single) * surface.occlusion;
    return diffuse + specular;
}

fn reflection_direction(surface: Surface, brdf: Brdf) -> vec3f {
    var normal = surface.normal;
#if LAYERS
    if surface.anisotropy > 0.0 {
        let groove = cross(surface.normal, surface.grain);
        let across = cross(groove, surface.view);
        let bent = cross(across, groove);
        let keep = 1.0 - surface.anisotropy * (1.0 - surface.roughness);
        let squared = keep * keep;
        normal = normalize(mix(bent / max(length(bent), 0.0001), surface.normal, squared * squared));
    }
#endif
    let mirror = reflect(-surface.view, normal);
    return normalize(mix(mirror, surface.normal, brdf.alpha * brdf.alpha));
}
