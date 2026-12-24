#import bitey::air_march

@group(0) @binding(6) var haze_out: texture_storage_3d<rgba16float, write>;

fn stored_haze(haze: vec4f) -> vec4f {
    return vec4f(min(haze.rgb * effect_stored(), vec3f(60000.0)), haze.a);
}

@compute @workgroup_size(8, 8)
fn air_haze(@builtin(global_invocation_id) id: vec3u) {
    let size = textureDimensions(haze_out);
    let direction = effect_direction((vec2f(id.xy) + 0.5) / vec2f(size.xy));
    let radius = march_radius();
    let most = march_reach(radius, direction.y);
    var seen = MarchResult(vec3f(0.0), vec3f(1.0));
    var before = 0.0;
    for (var i = 0u; i < size.z; i++) {
        let part = f32(i + 1u) / f32(size.z);
        let along = air.haze_reach * part * part;
        if (air.painted != 0u) {
            textureStore(haze_out, vec3i(vec3u(id.xy, i)), stored_haze(painted_haze(direction, along / air.kilometers)));
            continue;
        }
        let after = min(along, most);
        if (after > before) {
            seen = march_part(seen, radius, direction, before, after);
        }
        before = after;
        textureStore(haze_out, vec3i(vec3u(id.xy, i)), stored_haze(vec4f(seen.light * effect.sun_color, dot(seen.through, vec3f(0.3333333)))));
    }
}
