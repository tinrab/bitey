#import bitey::air

@group(0) @binding(0) var air_out: texture_storage_2d<rgba16float, write>;

@compute @workgroup_size(8, 8)
fn air_transmittance(@builtin(global_invocation_id) id: vec3u) {
    let size = vec2f(textureDimensions(air_out));
    let uv = vec2f(id.xy) / (size - 1.0);
    let most = sqrt(air.top * air.top - air.radius * air.radius);
    let rho = most * uv.y;
    let radius = sqrt(rho * rho + air.radius * air.radius);
    let shortest = air.top - radius;
    let reach = shortest + uv.x * (rho + most - shortest);
    var up = 1.0;
    if (reach > 0.0) {
        up = clamp((most * most - rho * rho - reach * reach) / (2.0 * radius * reach), -1.0, 1.0);
    }
    let stride = reach / 48.0;
    var depth = vec3f(0.0);
    for (var i = 0u; i < 48u; i++) {
        let t = (f32(i) + 0.5) * stride;
        let height = sqrt(radius * radius + t * t + 2.0 * radius * up * t) - air.radius;
        depth += air_medium(height).extinction * stride;
    }
    textureStore(air_out, vec2i(id.xy), vec4f(exp(-depth), 1.0));
}
