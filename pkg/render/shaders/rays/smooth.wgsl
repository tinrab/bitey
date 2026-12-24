#import bitey::rays::pixel

@group(2) @binding(4) var diffuse_in: texture_2d<f32>;
@group(2) @binding(5) var shine_in: texture_2d<f32>;
@group(2) @binding(6) var ages_in: texture_2d<f32>;
@group(2) @binding(7) var diffuse_out: texture_storage_2d<rgba16float, write>;
@group(2) @binding(8) var shine_out: texture_storage_2d<rgba16float, write>;

fn noise_of(value: vec4f, age: f32) -> f32 {
    if ray.step > 1u {
        return value.a;
    }
    let bright = luminance_of(value.rgb);
    let spread = max(value.a - bright * bright, 0.0);
    return spread + bright * bright * max(4.0 - age, 0.0);
}

@compute @workgroup_size(8, 8)
fn smooth_compute(@builtin(global_invocation_id) id: vec3u) {
    if any(id.xy >= ray.size) {
        return;
    }
    let p = pixel_at(id.xy);
    if !p.there {
        textureStore(diffuse_out, id.xy, vec4f(0.0));
        textureStore(shine_out, id.xy, vec4f(0.0));
        return;
    }
    let own_ages = textureLoad(ages_in, id.xy, 0);
    let diffuse = textureLoad(diffuse_in, id.xy, 0);
    let shine = textureLoad(shine_in, id.xy, 0);
    let own_noise = vec2f(noise_of(diffuse, own_ages.x), noise_of(shine, own_ages.y));
    var noise = vec2f(0.0);
    var noise_whole = 0.0;
    for (var y = -1; y <= 1; y += 1) {
        for (var x = -1; x <= 1; x += 1) {
            let at = clamp(vec2i(id.xy) + vec2i(x, y), vec2i(0), vec2i(ray.size) - 1);
            let share = 1.0 / f32(1 + abs(x) + abs(y));
            let ages = textureLoad(ages_in, at, 0);
            noise += share * vec2f(noise_of(textureLoad(diffuse_in, at, 0), ages.x), noise_of(textureLoad(shine_in, at, 0), ages.y));
            noise_whole += share;
        }
    }
    noise /= noise_whole;
    let bright = vec2f(luminance_of(diffuse.rgb), luminance_of(shine.rgb));
    let room = 4.0 * sqrt(max(noise, vec2f(0.0))) + vec2f(0.002);
    let pixel_size = p.depth * 2.0 / max(abs(view.view_to_clip[1].y) * f32(ray.size.y), 1.0);
    let flat_room = select(pixel_size, 2.0 / max(abs(view.view_to_clip[1].y) * f32(ray.size.y), 1.0), has(RAYS_FLAT)) * f32(ray.step) + 0.001;
    let shine_reach = clamp(p.roughness * p.roughness * 90.0, 4.0, 40.0);
    let keeps_shine = shine_reach >= f32(ray.step);
    var diffuse_sum = vec4f(diffuse.rgb, own_noise.x);
    var shine_sum = vec4f(shine.rgb, own_noise.y);
    var whole = vec2f(1.0);
    for (var y = -1; y <= 1; y += 1) {
        for (var x = -1; x <= 1; x += 1) {
            if x == 0 && y == 0 {
                continue;
            }
            let at = vec2i(id.xy) + vec2i(x, y) * i32(ray.step);
            if any(at < vec2i(0)) || any(at >= vec2i(ray.size)) {
                continue;
            }
            let q = pixel_at(vec2u(at));
            if !q.there {
                continue;
            }
            let kernel = select(0.5, 0.25, x != 0 && y != 0);
            let turn = pow(max(dot(p.normal, q.normal), 0.0), 64.0);
            let gap = abs(dot(p.normal, q.position - p.position)) / flat_room;
            let shape = kernel * turn * exp(-gap);
            let ages = textureLoad(ages_in, at, 0);
            let d = textureLoad(diffuse_in, at, 0);
            let s = textureLoad(shine_in, at, 0);
            let differs = abs(vec2f(luminance_of(d.rgb), luminance_of(s.rgb)) - bright) / room;
            let a = shape * exp(-differs.x);
            diffuse_sum += vec4f(d.rgb * a, noise_of(d, ages.x) * a * a);
            whole.x += a;
            if keeps_shine {
                let b = shape * exp(-differs.y) * exp(-abs(p.roughness - q.roughness) * 16.0);
                shine_sum += vec4f(s.rgb * b, noise_of(s, ages.y) * b * b);
                whole.y += b;
            }
        }
    }
    var diffuse_done = vec4f(diffuse_sum.rgb / whole.x, diffuse_sum.a / (whole.x * whole.x));
    var shine_done = vec4f(shine_sum.rgb / whole.y, shine_sum.a / (whole.y * whole.y));
    if ray.last_step != 0u {
        diffuse_done.a = p.depth;
        shine_done.a = normal_packed(p.normal);
    }
    textureStore(diffuse_out, id.xy, diffuse_done);
    textureStore(shine_out, id.xy, shine_done);
}
