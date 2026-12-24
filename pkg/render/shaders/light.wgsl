#import bitey::pbr
#import bitey::light_rows
#import bitey::shadow
#import bitey::light_picture
#import bitey::area_light
#import bitey::contact

struct LightSample {
    to_light: vec3f,
    spread: f32,
    radiance: vec3f,
}

var<private> light_passes: bool;

fn lit_side(normal: vec3f, to_light: vec3f) -> vec3f {
    if light_passes && dot(normal, to_light) < 0.0 {
        return -normal;
    }
    return normal;
}

fn sun_tint(word: u32) -> vec3f {
    let root = vec3f(vec3u(word, word >> 10u, word >> 20u) & vec3u(1023u)) / 1023.0;
    return root * root;
}

fn lamp_strength(row: LightRow, squared: f32, to_light: vec3f) -> f32 {
    var strength = light_falloff(squared, row.range);
    if light_kind(row) == LIGHT_SPOT {
        let cone = saturate(-dot(row.direction, to_light) * row.spot_scale + row.spot_offset);
        strength *= cone * cone;
    } else if light_kind(row) == LIGHT_RECT {
        let frame = light_frames[row.kind >> LIGHT_FRAME_SHIFT];
        strength *= saturate(-dot(row.direction, to_light)) * 4.0 * frame.half_width * frame.half_height;
    }
    return strength;
}

fn sun_in_air(index: u32, position: vec3f, depth: f32) -> LightSample {
    let sun = light_params.suns[index];
    let row = light_row(sun.x);
    var out: LightSample;
    out.to_light = -row.direction;
    out.spread = row.size;
    if (row.kind & LIGHT_VOLUMETRIC) == 0u {
        return out;
    }
    out.radiance = row.color * sun_tint(sun.w) * sun_open(sun.y, sun.z, depth, position);
    if (row.kind & LIGHT_PICTURE) != 0u {
        out.radiance *= light_picture(row, position);
    }
    return out;
}

fn local_in_air(index: u32, position: vec3f, least: f32) -> LightSample {
    let row = light_row(index);
    let offset = row.position - position;
    let squared = dot(offset, offset);
    let away = max(sqrt(squared), 0.0001);
    var out: LightSample;
    out.to_light = offset / away;
    out.spread = row.size / away;
    if (row.kind & LIGHT_VOLUMETRIC) == 0u {
        return out;
    }
    var strength = lamp_strength(row, max(squared, least * least), out.to_light);
    if strength > 0.0 && row.shadow != NO_SHADOW {
        strength *= atlas_open(row.shadow, light_kind(row) != LIGHT_SPOT, row.position, position);
    }
    out.radiance = row.color * strength;
    if strength > 0.0 && (row.kind & LIGHT_PICTURE) != 0u {
        out.radiance *= light_picture(row, position);
    }
    return out;
}

fn live_brdf(row: LightRow, surface: Surface, brdf: Brdf) -> Brdf {
    var out = brdf;
    if (row.kind & LIGHT_BAKED) != 0u && surface.baked.w > 0.0 {
        out.diffuse = vec3f(0.0);
    }
    return out;
}

var<private> lights_chosen: bool;

fn light_reaches(layers: u32, surface: Surface) -> bool {
    return (layers & surface.layers) != 0u && !(lights_chosen && layers == 0xffffffffu);
}

var<private> light_pixel: vec2f;

fn one_light(index: u32, is_sun: bool, surface: Surface, brdf: Brdf, depth: f32) -> vec3f {
    var sun = vec4u(index, 0u, 0u, 0u);
    if is_sun {
        sun = light_params.suns[index];
    }
    let row = light_row(sun.x);
    if !light_reaches(row.layers, surface) {
        return vec3f(0.0);
    }
    let live = live_brdf(row, surface, brdf);
    let frame = light_frames[row.kind >> LIGHT_FRAME_SHIFT];
    var to_light = -row.direction;
    var away = 1.0e9;
    var spread = row.size;
    var radiance = row.color;
    var is_area = false;
    if is_sun {
        if dot(lit_side(surface.face_normal, to_light), to_light) <= -0.2 {
            return vec3f(0.0);
        }
        radiance *= sun_tint(sun.w);
    } else {
        let offset = row.position - surface.position;
        let squared = dot(offset, offset);
        away = max(sqrt(squared), 0.0001);
        to_light = offset / away;
#if !NO_AREA_LIGHTS
        is_area = light_kind(row) == LIGHT_RECT;
        if is_area {
            let ratio = squared / max(row.range * row.range, 0.000001);
            let window = saturate(1.0 - ratio * ratio);
            if window <= 0.0 || -dot(offset, row.direction) <= 0.001 * (frame.half_width + frame.half_height) {
                return vec3f(0.0);
            }
            radiance *= area_light(surface, live, frame, row.position, row.direction) * window * window;
        }
#endif
        if !is_area {
            spread = row.size / away;
            radiance *= lamp_strength(row, squared, to_light);
        }
    }
    if all(radiance <= vec3f(0.0)) {
        return vec3f(0.0);
    }
    let side = lit_side(surface.face_normal, to_light);
    let soft = (row.kind & LIGHT_SOFT) != 0u;
    if is_sun {
        radiance *= sun_lit(sun.y, sun.z, depth, surface.position, side, to_light, soft);
    }
#if !NO_LAMP_SHADOWS
    if !is_sun && row.shadow != NO_SHADOW {
        radiance *= atlas_lit(row.shadow, light_kind(row) != LIGHT_SPOT, row.position, row.direction, surface.position, side, to_light, select(0.0, row.size, soft));
    }
#endif
    if all(radiance <= vec3f(0.0)) {
        return vec3f(0.0);
    }
#if !NO_LIGHT_PICTURES
    if !is_area && (row.kind & LIGHT_PICTURE) != 0u {
        radiance *= light_picture(row, surface.position);
    }
#endif
#if !NO_CONTACT_SHADOWS
    if (row.kind & LIGHT_CONTACT) != 0u && !shadows_ignored {
        radiance *= contact_open(surface.position, side, to_light, away, light_pixel);
    }
#endif
    if is_area {
        return radiance;
    }
    return direct_light_wide(surface, live, to_light, radiance, spread);
}

fn direct_lighting(surface: Surface, brdf: Brdf) -> vec3f {
    light_passes = surface.through > 0.0;
    shadows_ignored = (surface.flags & 256u) != 0u;
    var total = vec3f(0.0);
    light_pixel = floor(surface.pixel);
    if any(view.jitter != vec2f(0.0)) {
        light_pixel += 5.588238 * f32(view.frame % 64u);
    }
    shadow_turn = pixel_noise(light_pixel);
    shadow_side = pixel_noise(light_pixel.yx + vec2f(47.0, 17.0));
    let depth = light_depth(surface.position);
    let cell = light_cell(surface.pixel, depth);
    let suns = light_params.counts.x;
    for (var i = 0u; i < suns + cell.lights; i += 1u) {
        let is_sun = i < suns;
        var index = i;
        if !is_sun {
            index = light_index(cell.first + i - suns);
        }
        total += one_light(index, is_sun, surface, brdf, depth);
    }
    return total;
}

fn lighting(surface: Surface) -> vec3f {
    let brdf = brdf_of(surface);
    let ambient = light_params.ambient.rgb;
    return direct_lighting(surface, brdf) + ambient_light(surface, brdf, ambient, ambient);
}
