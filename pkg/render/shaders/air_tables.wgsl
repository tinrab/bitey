#import bitey::air

@group(0) @binding(2) var air_transmittance_table: texture_2d<f32>;
@group(0) @binding(3) var air_bounce_table: texture_2d<f32>;
@group(0) @binding(4) var air_ground_table: texture_2d<f32>;
@group(0) @binding(5) var air_sampler: sampler;

fn air_sun(radius: f32, up: f32) -> vec3f {
    let size = vec2f(textureDimensions(air_transmittance_table));
    let horizon = -sqrt(max(0.0, 1.0 - (air.radius * air.radius) / (radius * radius)));
    let shown = smoothstep(-0.0047, 0.0047, up - horizon);
    return shown * textureSampleLevel(air_transmittance_table, air_sampler, (air_transmittance_uv(radius, max(up, horizon)) * (size - 1.0) + 0.5) / size, 0.0).rgb;
}

fn air_bounced(radius: f32, up: f32) -> vec3f {
    let size = vec2f(textureDimensions(air_bounce_table));
    let uv = vec2f(up * 0.5 + 0.5, clamp((radius - air.radius) / (air.top - air.radius), 0.0, 1.0));
    return textureSampleLevel(air_bounce_table, air_sampler, (uv * (size - 1.0) + 0.5) / size, 0.0).rgb;
}
