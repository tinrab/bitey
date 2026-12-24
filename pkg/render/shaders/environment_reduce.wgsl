@group(0) @binding(0) var reduce_out: texture_storage_2d<rgba16float, write>;
@group(0) @binding(1) var reduce_source: texture_2d<f32>;

@compute @workgroup_size(8, 8)
fn environment_reduce(@builtin(global_invocation_id) id: vec3u) {
    let last = vec2i(textureDimensions(reduce_source)) - 1;
    let at = vec2i(id.xy) * 2;
    var sum = vec4f(0.0);
    for (var i = 0; i < 4; i++) {
        sum += textureLoad(reduce_source, min(at + vec2i(i & 1, i >> 1u), last), 0);
    }
    textureStore(reduce_out, vec2i(id.xy), sum * 0.25);
}
