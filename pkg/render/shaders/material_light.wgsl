#import bitey::core
#import bitey::pbr
#import bitey::light
#import bitey::environment
#import bitey::ray_light
#import bitey::baked

fn full_brdf(surface: Surface) -> Brdf {
    if environment_ready() {
        let n_dot_v = max(dot(surface.normal, surface.view), 0.0001);
        return brdf_with(surface, n_dot_v, environment_brdf(n_dot_v, clamp(surface.roughness, 0.045, 1.0)));
    }
    return brdf_of(surface);
}

var<private> screen_pixel: vec2f;
var<private> screen_solid: bool;

fn light_from_around(surface: Surface, normal: vec3f) -> vec3f {
    if surface.baked.a > 0.0 {
        return surface.baked.rgb;
    }
    var left = 1.0;
    var total = vec3f(0.0);
#if !NO_PROBES
    if light_params.counts.w != 0u {
        let cell = light_cluster(light_params.counts.w + cluster_of(surface.pixel, light_depth(surface.position)));
        for (var i = 0u; i < cell.y && left > 0.001; i += 1u) {
            let code = light_index(cell.x + i);
            if (code & VOLUME_CODE) != 0u {
                let row = light_volume_row(code & ~VOLUME_CODE);
                let p = boxed(row.box_x, row.box_y, row.box_z, surface.position);
                let share = box_share(p, row.half_size, vec3f(row.fade)) * left;
                if share > 0.0 {
                    total += volume_irradiance(row, p, normal) * share;
                    left -= share;
                }
            } else if probe_rows[code].diffuse > 0.0 {
                let share = probe_share(code, surface.position) * left;
                if share > 0.0 {
                    total += probe_irradiance(code, normal) * share;
                    left -= share;
                }
            }
        }
    }
#endif
    if left <= 0.001 {
        return total;
    }
    var rest = light_params.ambient.rgb;
    if environment_ready() {
        rest += environment_irradiance(normal);
    }
    return total + rest * left;
}

fn mirrored_from_around(surface: Surface, direction: vec3f, roughness: f32) -> vec3f {
    var left = 1.0;
    var soft = 0.0;
    var total = vec3f(0.0);
    var spread = vec3f(0.0);
#if !NO_PROBES
    if light_params.counts.w != 0u {
        let cell = light_cluster(light_params.counts.w + cluster_of(surface.pixel, light_depth(surface.position)));
        for (var i = 0u; i < cell.y && left > 0.001; i += 1u) {
            let code = light_index(cell.x + i);
            if (code & VOLUME_CODE) != 0u {
                let row = light_volume_row(code & ~VOLUME_CODE);
                let p = boxed(row.box_x, row.box_y, row.box_z, surface.position);
                let share = box_share(p, row.half_size, vec3f(row.fade)) * (1.0 - soft);
                if share > 0.0 {
                    spread += volume_irradiance(row, p, direction) * share;
                    soft += share;
                }
            } else {
                let share = probe_share(code, surface.position) * left;
                if share > 0.0 {
                    total += probe_reflection(code, surface.position, direction, roughness) * share;
                    left -= share;
                }
            }
        }
    }
#endif
    if left <= 0.001 {
        return total;
    }
    var rest = light_params.ambient.rgb;
    var blur = 1.0;
    if environment_ready() {
        rest += environment_reflection(direction, roughness);
        blur = smoothstep(0.15, 0.6, roughness);
    }
    if surface.baked.a > 0.0 && soft < 1.0 {
        spread += surface.baked.rgb * (1.0 - soft);
        soft = 1.0;
    }
    return total + (rest * (1.0 - soft * blur) + spread * blur) * left;
}

fn surroundings(bare: Surface, brdf: Brdf, mirrored: bool) -> vec3f {
    var surface = bare;
    var hit = vec4f(0.0);
#if !NO_SCREEN_LIGHT
    if screen_solid {
        surface.occlusion *= screen_open(screen_pixel);
        hit = screen_reflection(screen_pixel);
    }
#endif
    let irradiance = light_from_around(surface, surface.normal);
    var reflected = vec3f(0.0);
    if !mirrored {
        reflected = mix(mirrored_from_around(surface, reflection_direction(surface, brdf), surface.roughness), hit.rgb, hit.a);
#if BLEND
        if surface.transmission > 0.0 {
            let traced = glass_rays(screen_pixel, surface.depth).mirrored;
            reflected = mix(reflected, traced.rgb, traced.a);
        }
#endif
    }
    var total = ambient_light(surface, brdf, irradiance, reflected);
#if LAYERS
    if surface.through > 0.0 {
        total += light_from_around(surface, -surface.normal) * light_through(surface) * surface.occlusion;
    }
    if surface.clearcoat > 0.0 {
        let rough = varnish_roughness(surface);
        let shown = mix(mirrored_from_around(surface, reflect(-surface.view, surface.clearcoat_normal), rough), hit.rgb, hit.a);
        let share = varnish_albedo(surface);
        let n_dot_v = max(dot(surface.clearcoat_normal, surface.view), 0.0001);
        total = total * (1.0 - share) + shown * share * specular_occlusion(n_dot_v, surface.occlusion, rough * rough);
    }
#endif
    return total;
}

var<private> glass_seen: vec3f;
var<private> glass_share: vec3f;

var<private> glass_across: array<vec3f, 2>;
var<private> glass_down: array<vec3f, 2>;

fn glass_bend(position: vec3f, normal: vec3f, toward: vec3f, thickness: f32, ior: f32) -> vec2f {
    let bent = refract(toward, normal, 1.0 / max(ior, 1.0));
    let exit = view.world_to_clip * vec4f(position + bent * thickness, 1.0);
    let spot = exit.xy / max(exit.w, 0.0001);
    return vec2f(spot.x * 0.5 + 0.5, 0.5 - spot.y * 0.5);
}

fn glass_next(surface: Surface, step: array<vec3f, 2>, ior: f32) -> vec2f {
    var toward = -surface.view;
    if view.view_to_clip[3].w == 0.0 {
        toward = normalize(toward * distance(view.eye, surface.position) + step[0]);
    }
    return glass_bend(surface.position + step[0], normalize(surface.normal + step[1]), toward, surface.thickness, ior);
}

fn glass_picture(surface: Surface, ior: f32, spread: f32) -> vec3f {
    let spot = glass_bend(surface.position, surface.normal, -surface.view, surface.thickness, ior);
    return glass_behind(spot, glass_next(surface, glass_across, ior) - spot, glass_next(surface, glass_down, ior) - spot, spread);
}

fn seen_behind(surface: Surface) -> vec3f {
    let spread = saturate(surface.roughness * saturate(surface.ior * 2.0 - 2.0));
    let seen = glass_picture(surface, surface.ior, spread);
#if LAYERS
    if surface.dispersion > 0.0 && surface.thickness > 0.0 {
        let apart = (surface.ior - 1.0) * 0.025 * surface.dispersion;
        return vec3f(glass_picture(surface, surface.ior - apart, spread).r, seen.g, glass_picture(surface, surface.ior + apart, spread).b);
    }
#endif
    return seen;
}

fn through_glass(surface: Surface, brdf: Brdf) -> vec3f {
    var share = surface.color * surface.transmission * (1.0 - saturate(surface.metallic)) * (vec3f(1.0) - directional_albedo(brdf));
    var clear = vec3f(1.0);
#if LAYERS
    clear = exp(-surface.absorption * surface.thickness);
    if surface.clearcoat > 0.0 {
        share *= 1.0 - varnish_albedo(surface);
    }
#endif
    glass_share = saturate(share * clear);
    let traced = glass_rays(screen_pixel, surface.depth).behind;
    glass_seen = saturate(share) * traced.rgb;
    if traced.a < 0.999 {
        glass_seen += seen_behind(surface) * glass_share * (1.0 - traced.a);
    }
    return glass_seen;
}

fn unlit_brdf(brdf: Brdf) -> Brdf {
    return Brdf(vec3f(0.0), brdf.alpha, vec3f(0.0), brdf.n_dot_v, vec3f(0.0), 0.0, brdf.terms);
}

fn full_lighting(surface: Surface) -> vec3f {
    let brdf = full_brdf(surface);
    var total = vec3f(0.0);
    var direct = brdf;
    var around = brdf;
    var direct_left = true;
    var around_left = true;
    var mirrored = false;
#if BLEND && !NO_RAY_LIGHT
    let film = glass_rays(screen_pixel, surface.depth).mirrored;
    if surface.transmission <= 0.0 && film.a > 0.0 {
        total = ray_lighting(surface, brdf, RayShare(film.rgb, vec3f(0.0), true));
        if (view.mode & RAY_HAS_INDIRECT) != 0u {
            around.diffuse = vec3f(0.0);
        }
    }
#endif
#if !BLEND && !NO_RAY_LIGHT
    var light: RayShare;
    if ray_lit() {
        light = ray_share(surface.pixel, surface.depth, surface.normal);
    }
    let direct_there = (view.mode & RAY_HAS_DIRECT) != 0u;
    let around_there = (view.mode & RAY_HAS_INDIRECT) != 0u;
    let doubled = surface.baked.a > 0.0 && direct_there && !around_there;
    if light.found && !doubled {
        total = ray_lighting(surface, brdf, light);
        mirrored = ray_mirrors(surface.roughness);
        let some_chosen = light_params.counts.z != 0u;
#if LAYERS
        if direct_there {
            direct = unlit_brdf(brdf);
            if some_chosen {
                var plain = surface;
                plain.clearcoat = 0.0;
                plain.through = 0.0;
                lights_chosen = true;
                total += direct_lighting(plain, brdf);
                lights_chosen = false;
            }
        }
        if around_there {
            around = unlit_brdf(brdf);
        }
        total *= 1.0 - varnish_albedo(surface);
#else
        direct_left = !direct_there || some_chosen;
        around_left = !around_there;
        lights_chosen = direct_there;
#endif
    }
#endif
    if direct_left {
        total += direct_lighting(surface, direct);
    }
    lights_chosen = false;
    if around_left {
        total += surroundings(surface, around, mirrored);
    }
#if !NO_GLASS
    if surface.transmission > 0.0 {
        total += through_glass(surface, brdf);
    }
#endif
    return total;
}
