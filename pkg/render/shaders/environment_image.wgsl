#import bitey::equirect

@group(0) @binding(0) var environment_out: texture_storage_2d<rgba16float, write>;
#if CUBE
@group(0) @binding(1) var environment_image: texture_cube<f32>;
#else
@group(0) @binding(1) var environment_image: texture_2d<f32>;
#endif
@group(0) @binding(2) var environment_image_sampler: sampler;

#if CUBE
fn environment_read(uv: vec2f) -> vec3f {
    let direction = equirect_direction(uv);
    return textureSampleLevel(environment_image, environment_image_sampler, vec3f(direction.x, direction.y, -direction.z), 0.0).rgb;
}
#else
fn environment_texel(x: i32, y: i32) -> vec3f {
    let size = vec2i(textureDimensions(environment_image));
    return textureLoad(environment_image, vec2i((x + size.x) % size.x, clamp(y, 0, size.y - 1)), 0).rgb;
}

fn environment_read(uv: vec2f) -> vec3f {
    let spot = uv * vec2f(textureDimensions(environment_image)) - 0.5;
    let base = vec2i(floor(spot));
    let part = fract(spot);
    let upper = mix(environment_texel(base.x, base.y), environment_texel(base.x + 1, base.y), part.x);
    let lower = mix(environment_texel(base.x, base.y + 1), environment_texel(base.x + 1, base.y + 1), part.x);
    return mix(upper, lower, part.y);
}
#endif

@compute @workgroup_size(8, 8)
fn environment_convert(@builtin(global_invocation_id) id: vec3u) {
    let size = vec2f(textureDimensions(environment_out));
    var sum = vec3f(0.0);
    for (var i = 0u; i < 16u; i++) {
        let inside = (vec2f(f32(i & 3u), f32(i >> 2u)) + 0.5) * 0.25;
        let uv = (vec2f(id.xy) + inside) / size;
        let color = environment_read(uv);
        sum += clamp(color, vec3f(0.0), vec3f(60000.0));
    }
    textureStore(environment_out, vec2i(id.xy), vec4f(sum / 16.0, 1.0));
}
