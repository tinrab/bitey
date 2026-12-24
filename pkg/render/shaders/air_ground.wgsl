#import bitey::air
#import bitey::air_tables

@group(0) @binding(0) var air_out: texture_storage_2d<rgba16float, write>;

@compute @workgroup_size(8, 1)
fn air_ground(@builtin(global_invocation_id) id: vec3u) {
    let sun_up = f32(id.x) / f32(textureDimensions(air_out).x - 1u) * 2.0 - 1.0;
    let sun = vec3f(sqrt(max(0.0, 1.0 - sun_up * sun_up)), sun_up, 0.0);
    let radius = air_lowest();
    let origin = vec3f(0.0, radius, 0.0);
    var light = vec3f(0.0);
    for (var i = 0u; i < 128u; i++) {
        let height = sqrt((f32(i) + 0.5) / 128.0);
        let turn = f32(i) * 2.39996323;
        let flat_ = sqrt(1.0 - height * height);
        let direction = vec3f(flat_ * cos(turn), height, flat_ * sin(turn));
        let reach = air_to_top(radius, direction.y);
        let cosine = dot(direction, sun);
        let clear = air_phase_clear(cosine);
        let haze = air_phase_haze(cosine);
        var through = vec3f(1.0);
        var before = 0.0;
        for (var j = 0u; j < 24u; j++) {
            let part = f32(j + 1u) / 24.0;
            let after = reach * part * part;
            let stride = after - before;
            let point = origin + direction * (before + stride * 0.5);
            before = after;
            let far = length(point);
            let up = dot(point, sun) / far;
            let medium = air_medium(far - air.radius);
            let scattered = air_sun(far, up) * (medium.clear * clear + medium.haze * haze + medium.layer * air_phase_layer(cosine)) + air_bounced(far, up) * (medium.clear + medium.haze + medium.layer);
            let step_through = exp(-medium.extinction * stride);
            light += through * scattered * (1.0 - step_through) / max(medium.extinction, vec3f(0.0000001));
            through *= step_through;
        }
    }
    textureStore(air_out, vec2i(i32(id.x), 0), vec4f(light / 128.0, 1.0));
}
