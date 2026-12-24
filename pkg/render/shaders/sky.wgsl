#import bitey::screen
#import bitey::air_march
#import bitey::sky_uv
#import bitey::equirect
#import bitey::turn

@group(0) @binding(6) var sky_map: texture_2d<f32>;
@group(0) @binding(7) var sky_depth: texture_depth_2d;
#if CUBE
@group(0) @binding(8) var sky_environment: texture_cube<f32>;
#else
@group(0) @binding(8) var sky_environment: texture_2d<f32>;
#endif

fn sky_disk(direction: vec3f) -> f32 {
    let apart = acos(clamp(dot(direction, effect.sun_direction), -1.0, 1.0));
    return 1.0 - smoothstep(effect.sun_radius * 0.85, effect.sun_radius * 1.1 + 0.00001, apart);
}

fn sky_color(direction: vec3f) -> vec3f {
    if (air.painted != 0u) {
        return painted_sky(direction) + sky_disk(direction) * step(0.0, direction.y) * air.sun_disk * effect.sun_color;
    }
    let radius = march_radius();
    let size = vec2f(textureDimensions(sky_map));
    var color = vec3f(0.0);
    if (radius - air.radius > (air.top - air.radius) * 0.05) {
        color = march_sky(direction, 40u);
    } else {
        let uv = sky_uv(direction, radius, effect.sun_direction);
        color = textureSampleLevel(sky_map, air_sampler, (uv * (size - 1.0) + 0.5) / size, 0.0).rgb;
    }
    if (air_to_ground(radius, direction.y) < 0.0) {
        color += sky_disk(direction) * air.sun_disk * march_sun(radius, direction.y);
    }
    return color * effect.sun_color;
}

#if CUBE
fn sky_picture(direction: vec3f) -> vec3f {
    return textureSampleLevel(sky_environment, air_sampler, vec3f(direction.x, direction.y, -direction.z), 0.0).rgb;
}
#else
fn sky_picture(direction: vec3f) -> vec3f {
    let size = vec2f(textureDimensions(sky_environment));
    var uv = equirect_uv(direction);
    uv.y = clamp(uv.y, 0.5 / size.y, 1.0 - 0.5 / size.y);
    let spot = uv * size - 0.5;
    let base = floor(spot);
    let part = spot - base;
    let wide = i32(size.x);
    let tall = i32(size.y) - 1;
    let left = (i32(base.x) + wide) % wide;
    let right = (left + 1) % wide;
    let top = clamp(i32(base.y), 0, tall);
    let low = min(top + 1, tall);
    let upper = mix(textureLoad(sky_environment, vec2i(left, top), 0).rgb, textureLoad(sky_environment, vec2i(right, top), 0).rgb, part.x);
    let lower = mix(textureLoad(sky_environment, vec2i(left, low), 0).rgb, textureLoad(sky_environment, vec2i(right, low), 0).rgb, part.x);
    return mix(upper, lower, part.y);
}
#endif

@fragment
fn sky_fragment(in: ScreenOut) -> @location(0) vec4f {
    let depth = textureLoad(sky_depth, vec2i(in.position.xy), 0);
    let direction = effect_direction(in.uv);
    if (depth <= 0.0) {
        let sight = sky_sight(in.uv);
        if ((effect.flags & (EFFECT_OVER | EFFECT_HIDDEN)) != 0u) {
            return vec4f(0.0);
        }
        if ((effect.flags & EFFECT_ATMOSPHERE) != 0u) {
            return vec4f(min(sky_color(sight) * effect_stored(), vec3f(60000.0)), 1.0);
        }
        return vec4f(min(sky_picture(turned(effect.environment_turn, sight)) * effect.environment_strength * effect_stored(), vec3f(60000.0)), 1.0);
    }
    if ((effect.flags & EFFECT_ATMOSPHERE) == 0u) {
        return vec4f(0.0);
    }
    let away = distance(effect_world(in.uv, depth), effect_world(in.uv, 1.0));
    if (air.painted != 0u) {
        let haze = painted_haze(direction, away);
        return vec4f(haze.rgb * effect_stored(), 1.0 - haze.a);
    }
    let seen = march_air(direction, away * air.kilometers, 12u);
    return vec4f(seen.light * effect.sun_color * effect_stored(), 1.0 - dot(seen.through, vec3f(0.3333333)));
}
