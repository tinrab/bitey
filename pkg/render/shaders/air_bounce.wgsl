#import bitey::air

@group(0) @binding(0) var air_out: texture_storage_2d<rgba16float, write>;
@group(0) @binding(2) var bounce_transmittance: texture_2d<f32>;
@group(0) @binding(3) var bounce_sampler: sampler;

fn bounce_light(radius: f32, up: f32) -> vec3f {
    if (air_to_ground(radius, up) >= 0.0) {
        return vec3f(0.0);
    }
    let size = vec2f(textureDimensions(bounce_transmittance));
    return textureSampleLevel(bounce_transmittance, bounce_sampler, (air_transmittance_uv(radius, up) * (size - 1.0) + 0.5) / size, 0.0).rgb;
}

@compute @workgroup_size(8, 8)
fn air_bounce(@builtin(global_invocation_id) id: vec3u) {
    let size = vec2f(textureDimensions(air_out));
    let uv = vec2f(id.xy) / (size - 1.0);
    let sun_up = uv.x * 2.0 - 1.0;
    let radius = mix(air_lowest(), air.top - (air.top - air.radius) * 0.00001, uv.y);
    let sun = vec3f(sqrt(max(0.0, 1.0 - sun_up * sun_up)), sun_up, 0.0);
    let origin = vec3f(0.0, radius, 0.0);
    var light = vec3f(0.0);
    var share = vec3f(0.0);
    for (var i = 0u; i < 64u; i++) {
        let cosine = 1.0 - 2.0 * (f32(i) + 0.5) / 64.0;
        let turn = f32(i) * 2.39996323;
        let flat_ = sqrt(1.0 - cosine * cosine);
        let direction = vec3f(flat_ * cos(turn), cosine, flat_ * sin(turn));
        let ground = air_to_ground(radius, direction.y);
        let reach = select(air_to_top(radius, direction.y), ground, ground >= 0.0);
        let stride = reach / 20.0;
        var through = vec3f(1.0);
        for (var j = 0u; j < 20u; j++) {
            let point = origin + direction * ((f32(j) + 0.5) * stride);
            let far = length(point);
            let medium = air_medium(far - air.radius);
            let scatter = medium.clear + medium.haze + medium.layer;
            let step_through = exp(-medium.extinction * stride);
            let kept = (1.0 - step_through) / max(medium.extinction, vec3f(0.0000001));
            light += through * scatter * kept * bounce_light(far, dot(point, sun) / far) / (4.0 * AIR_PI);
            share += through * scatter * kept;
            through *= step_through;
        }
        if (ground >= 0.0) {
            let point = normalize(origin + direction * reach);
            let facing = dot(point, sun);
            light += through * bounce_light(air_lowest(), facing) * max(facing, 0.0) * air.ground / AIR_PI;
        }
    }
    light /= 64.0;
    share = min(share / 64.0, vec3f(0.98));
    textureStore(air_out, vec2i(id.xy), vec4f(light / (1.0 - share), 1.0));
}
