@group(0) @binding(0) var table_out: texture_storage_2d<rgba16float, write>;

const TABLE_SAMPLES: u32 = 256u;
const TABLE_SIZE: f32 = 64.0;
const TABLE_FROM: u32 = 32u;

@compute @workgroup_size(8, 8)
fn environment_table(@builtin(global_invocation_id) id: vec3u) {
    let size = vec2f(TABLE_SIZE);
    let n_dot_v = (f32(id.x) + 0.5) / size.x;
    let rough = max((f32(id.y) + 0.5) / size.y, 0.03);
    let alpha = rough * rough;
    let a2 = alpha * alpha;
    let view = vec3f(sqrt(1.0 - n_dot_v * n_dot_v), 0.0, n_dot_v);
    var scale = 0.0;
    var bias = 0.0;
    for (var i = 0u; i < TABLE_SAMPLES; i++) {
        let first = (f32(i) + 0.5) / f32(TABLE_SAMPLES);
        let turn = f32(reverseBits(i)) * 2.3283064365386963e-10 * 6.28318530717959;
        let cosine = sqrt((1.0 - first) / (1.0 + (a2 - 1.0) * first));
        let sine = sqrt(max(0.0, 1.0 - cosine * cosine));
        let half_way = vec3f(sine * cos(turn), sine * sin(turn), cosine);
        let v_dot_h = max(dot(view, half_way), 0.0);
        let light = 2.0 * v_dot_h * half_way - view;
        if (light.z > 0.0) {
            let smith_v = light.z * sqrt(n_dot_v * n_dot_v * (1.0 - a2) + a2);
            let smith_l = n_dot_v * sqrt(light.z * light.z * (1.0 - a2) + a2);
            let shown = 2.0 * light.z * v_dot_h / ((smith_v + smith_l) * max(cosine, 0.0001));
            let edge = pow(1.0 - v_dot_h, 5.0);
            scale += (1.0 - edge) * shown;
            bias += edge * shown;
        }
    }
    textureStore(table_out, vec2i(id.xy + vec2u(TABLE_FROM, 0u)), vec4f(scale / f32(TABLE_SAMPLES), bias / f32(TABLE_SAMPLES), 0.0, 1.0));
}
