#import bitey::volume_row

@group(0) @binding(0) var<uniform> volume: VolumeRow;
@group(0) @binding(1) var march_source: texture_3d<f32>;
@group(0) @binding(2) var march_out: texture_storage_3d<rgba16float, write>;

@compute @workgroup_size(8, 8)
fn volume_march(@builtin(global_invocation_id) id: vec3u) {
    if any(vec2f(id.xy) >= volume.size.xy) {
        return;
    }
    let uv = (vec2f(id.xy) + 0.5) / volume.size.xy;
    var stretch = 1.0;
    if volume.perspective != 0u {
        let ndc = vec2f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
        stretch = length(vec3f((ndc + volume.ray.zw) * volume.ray.xy, 1.0));
    }
    var light = vec3f(0.0);
    var through = 1.0;
    let slices = u32(volume.size.z);
    for (var k = 0u; k < slices; k += 1u) {
        let here = textureLoad(march_source, vec3u(id.xy, k), 0);
        let thick = (volume_depth(volume, f32(k) + 1.0) - volume_depth(volume, f32(k))) * stretch;
        let step_through = exp(-here.a * thick);
        let gathered = select(here.rgb * thick, here.rgb * (1.0 - step_through) / max(here.a, 0.000001), here.a > 0.00001);
        light += through * gathered;
        through *= step_through;
        textureStore(march_out, vec3u(id.xy, k), vec4f(min(light, vec3f(60000.0)), through));
    }
}
