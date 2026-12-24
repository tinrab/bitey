#import bitey::air
#import bitey::air_tables
#import bitey::effect

struct MarchResult {
    light: vec3f,
    through: vec3f,
}

fn march_radius() -> f32 {
    return air.radius + max((effect.eye.y - air.sea_level) * air.kilometers, (air.top - air.radius) * 0.00001);
}

fn march_enter(radius: f32, up: f32) -> f32 {
    if (radius <= air.top) {
        return 0.0;
    }
    let side = radius * sqrt(max(0.0, 1.0 - up * up));
    if (up >= 0.0 || side >= air.top) {
        return -1.0;
    }
    return -radius * up - sqrt((air.top - side) * (air.top + side));
}

fn march_sun(radius: f32, up: f32) -> vec3f {
    let enter = march_enter(radius, up);
    if (enter < 0.0) {
        return vec3f(1.0);
    }
    if (enter == 0.0) {
        return air_sun(radius, up);
    }
    return air_sun(air.top, (radius * up + enter) / air.top);
}

fn march_part(so_far: MarchResult, radius: f32, direction: vec3f, before: f32, after: f32) -> MarchResult {
    let stride = after - before;
    let point = vec3f(0.0, radius, 0.0) + direction * (before + stride * 0.5);
    let far = length(point);
    let up = dot(point, effect.sun_direction) / far;
    let cosine = dot(direction, effect.sun_direction);
    let medium = air_medium(far - air.radius);
    let light = air_sun(far, up) * (medium.clear * air_phase_clear(cosine) + medium.haze * air_phase_haze(cosine) + medium.layer * air_phase_layer(cosine)) + air_bounced(far, up) * (medium.clear + medium.haze + medium.layer);
    let step_through = exp(-medium.extinction * stride);
    var out: MarchResult;
    out.light = so_far.light + so_far.through * light * (1.0 - step_through) / max(medium.extinction, vec3f(0.0000001));
    out.through = so_far.through * step_through;
    return out;
}

fn march_reach(radius: f32, up: f32) -> f32 {
    let ground = air_to_ground(radius, up);
    return select(air_to_top(radius, up), ground, ground >= 0.0);
}

fn march_from(radius: f32, direction: vec3f, limit: f32, steps: u32) -> MarchResult {
    var out = MarchResult(vec3f(0.0), vec3f(1.0));
    let enter = march_enter(radius, direction.y);
    let reach = min(limit, march_reach(radius, direction.y));
    if (enter < 0.0 || reach <= enter) {
        return out;
    }
    let lowest = clamp(-radius * direction.y, enter, reach);
    let first = -sqrt(lowest - enter);
    let last = sqrt(reach - lowest);
    var before = enter;
    for (var i = 0u; i < steps; i++) {
        let spot = mix(first, last, (f32(i) + 1.0) / f32(steps));
        let after = clamp(lowest + spot * abs(spot), before, reach);
        out = march_part(out, radius, direction, before, after);
        before = after;
    }
    return out;
}

fn march_air(direction: vec3f, limit: f32, steps: u32) -> MarchResult {
    return march_from(march_radius(), direction, limit, steps);
}

fn march_ground(up: f32) -> vec3f {
    let size = f32(textureDimensions(air_ground_table).x);
    return textureSampleLevel(air_ground_table, air_sampler, vec2f(((up * 0.5 + 0.5) * (size - 1.0) + 0.5) / size, 0.5), 0.0).rgb;
}

fn march_lit(up: f32) -> vec3f {
    return air.ground * (air_sun(air_lowest(), up) * max(up, 0.0) / AIR_PI + march_ground(up));
}

fn march_sky(direction: vec3f, steps: u32) -> vec3f {
    let radius = march_radius();
    if (air_to_ground(radius, direction.y) < 0.0) {
        return march_air(direction, 1000000.0, steps).light;
    }
    let tall = air.top - air.radius;
    let height = (radius - air.radius) / tall;
    let far = smoothstep(0.005, 0.01, height);
    var color = vec3f(0.0);
    if (far < 1.0) {
        let span = max(length(direction.xz), 0.0001);
        let level = vec3f(direction.x / span, 0.0, direction.z / span);
        let seen = march_from(min(radius, air.radius + tall * 0.005), level, tall * 0.005 / max(-direction.y, 0.0001), steps);
        color += (1.0 - far) * (seen.light + seen.through * march_lit(effect.sun_direction.y));
    }
    if (far > 0.0) {
        let seen = march_from(radius, direction, 1000000.0, steps);
        let spot = normalize(vec3f(0.0, radius, 0.0) + direction * march_reach(radius, direction.y));
        color += far * (seen.light + seen.through * march_lit(dot(spot, effect.sun_direction)));
    }
    return color;
}

fn painted_sky(direction: vec3f) -> vec3f {
    var color = mix(air.paint_horizon, air.paint_top, pow(clamp(direction.y, 0.0, 1.0), max(air.paint_bend, 0.01)));
    if (direction.y < 0.0) {
        color = mix(air.paint_horizon, air.paint_bottom, pow(clamp(-direction.y * 3.0, 0.0, 1.0), max(air.paint_bend, 0.01)));
    }
    let toward = max(dot(direction, effect.sun_direction), 0.0);
    return color + air.paint_glow * pow(toward, max(air.paint_glow_sharpness, 0.01));
}

fn sky_light(direction: vec3f, steps: u32) -> vec3f {
    if (air.painted != 0u) {
        return painted_sky(direction);
    }
    return march_sky(direction, steps) * effect.sun_color;
}

fn painted_haze(direction: vec3f, distance: f32) -> vec4f {
    let through = exp(-air.paint_haze * distance);
    let level = normalize(vec3f(direction.x, max(direction.y, 0.0) * 0.25, direction.z) + vec3f(0.0, 0.00001, 0.0));
    return vec4f(painted_sky(level) * (1.0 - through), through);
}
