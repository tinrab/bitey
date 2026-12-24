#import bitey::air_march
#import bitey::equirect

@group(0) @binding(6) var environment_out: texture_storage_2d<rgba16float, write>;

@compute @workgroup_size(8, 8)
fn environment_sky(@builtin(global_invocation_id) id: vec3u) {
    let size = vec2f(textureDimensions(environment_out));
    let direction = equirect_direction((vec2f(id.xy) + 0.5) / size);
    textureStore(environment_out, vec2i(id.xy), vec4f(min(sky_light(direction, 24u), vec3f(60000.0)), 1.0));
}
