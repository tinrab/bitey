#import bitey::rays::lamps
#import bitey::rays::cache

@group(2) @binding(6) var sky_cube: texture_cube<f32>;
@group(2) @binding(7) var sky_sampler: sampler;

fn sky_light(direction: vec3f) -> vec3f {
    return sky_seen(direction, 0.0);
}

fn sky_soft(direction: vec3f) -> vec3f {
    return sky_seen(direction, 0.5 * f32(textureNumLevels(sky_cube) - 1u));
}

fn sky_seen(direction: vec3f, level: f32) -> vec3f {
    var out = ray.ambient;
    if ray.sky > 0.0 {
        let d = turned(ray.turn, direction);
        out += textureSampleLevel(sky_cube, sky_sampler, vec3f(d.x, d.y, -d.z), level).rgb * ray.sky;
    }
    return out;
}

fn turned(q: vec4f, v: vec3f) -> vec3f {
    return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

fn bounce_color(s: HitSurface) -> vec3f {
    return s.color * mix(1.0, 0.7, saturate(s.metallic));
}

fn plain_color(s: HitSurface) -> vec3f {
    return select(vec3f(0.0), s.color, s.unlit);
}

fn own_glow(s: HitSurface) -> vec3f {
    return plain_color(s) + select(s.emissive, vec3f(0.0), has(RAYS_DIRECT));
}

fn light_on(s: HitSurface) -> vec3f {
    let known = cache_read(s.position, s.face_normal);
    if known.a >= 6.0 {
        return known.rgb;
    }
    let fresh = direct_at(s.position, s.normal, 4u, s.entity);
    let all = fresh + select(vec3f(0.0), known.rgb * 0.5, known.a > 0.0);
    cache_add(s.position, s.face_normal, all);
    return mix(all, known.rgb, known.a / 6.0);
}

fn light_from_hit(s: HitSurface) -> vec3f {
    if s.unlit {
        return own_glow(s);
    }
    return own_glow(s) + bounce_color(s) * light_on(s);
}

fn light_from_later_hit(s: HitSurface) -> vec3f {
    if s.unlit {
        return plain_color(s);
    }
    return bounce_color(s) * light_on(s);
}

fn held_back(light: vec3f) -> vec3f {
    let bright = luminance_of(light);
    return light * min(1.0, ray.limit / max(bright * stored_exposure(), 0.000001));
}
