#import bitey::air_march
#import bitey::sky_uv

@group(0) @binding(6) var sky_out: texture_storage_2d<rgba16float, write>;

@compute @workgroup_size(8, 8)
fn sky_view(@builtin(global_invocation_id) id: vec3u) {
    let uv = vec2f(id.xy) / (vec2f(textureDimensions(sky_out)) - 1.0);
    let direction = sky_direction(uv, march_radius(), effect.sun_direction);
    textureStore(sky_out, vec2i(id.xy), vec4f(march_sky(direction, 40u), 1.0));
}
