#import bitey::equirect

struct SpecularLevel {
    roughness: f32,
    samples: u32,
    first_face: u32,
    spare_b: f32,
}

@group(0) @binding(0) var<uniform> specular_level: SpecularLevel;
@group(0) @binding(1) var specular_source: texture_2d<f32>;
@group(0) @binding(2) var specular_sampler: sampler;
@group(0) @binding(3) var specular_out: texture_storage_2d_array<rgba16float, write>;

fn specular_face(face: u32, uv: vec2f) -> vec3f {
    let x = uv.x * 2.0 - 1.0;
    let y = 1.0 - uv.y * 2.0;
    switch face {
        case 0u: { return normalize(vec3f(1.0, y, -x)); }
        case 1u: { return normalize(vec3f(-1.0, y, x)); }
        case 2u: { return normalize(vec3f(x, 1.0, -y)); }
        case 3u: { return normalize(vec3f(x, -1.0, y)); }
        case 4u: { return normalize(vec3f(x, y, 1.0)); }
        default: { return normalize(vec3f(-x, y, -1.0)); }
    }
}

fn specular_radical(index: u32) -> f32 {
    return f32(reverseBits(index)) * 2.3283064365386963e-10;
}

fn specular_read(direction: vec3f, level: f32) -> vec3f {
    let size = vec2f(textureDimensions(specular_source));
    var uv = equirect_uv(direction);
    let margin = 0.5 * exp2(level) / size.y;
    uv.y = clamp(uv.y, margin, 1.0 - margin);
    return textureSampleLevel(specular_source, specular_sampler, uv, level).rgb;
}

@compute @workgroup_size(8, 8)
fn environment_specular_pass(@builtin(global_invocation_id) id: vec3u) {
    let size = f32(textureDimensions(specular_out).x);
    let raw = specular_face(id.z, (vec2f(id.xy) + 0.5) / size);
    let normal = vec3f(raw.x, raw.y, -raw.z);
    let up = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(normal.y) > 0.9);
    let tangent = normalize(cross(up, normal));
    let other = cross(normal, tangent);
    let alpha = specular_level.roughness * specular_level.roughness;
    let a2 = alpha * alpha;
    let source = vec2f(textureDimensions(specular_source));
    let texel_angle = 4.0 * EQUIRECT_PI / (source.x * source.y);
    let count = specular_level.samples;
    var sum = vec3f(0.0);
    var total = 0.0;
    for (var i = 0u; i < count; i++) {
        let first = (f32(i) + 0.5) / f32(count);
        let second = specular_radical(i);
        let cosine = sqrt((1.0 - first) / (1.0 + (a2 - 1.0) * first));
        let sine = sqrt(max(0.0, 1.0 - cosine * cosine));
        let turn = second * 2.0 * EQUIRECT_PI;
        let half_way = tangent * (sine * cos(turn)) + other * (sine * sin(turn)) + normal * cosine;
        let light = 2.0 * dot(normal, half_way) * half_way - normal;
        let facing = dot(normal, light);
        if (facing > 0.0) {
            let base = cosine * cosine * (a2 - 1.0) + 1.0;
            let chance = a2 / (EQUIRECT_PI * base * base) * 0.25;
            let sample_angle = 1.0 / (f32(count) * max(chance, 0.000001));
            let level = clamp(0.5 * log2(sample_angle / texel_angle) + 1.0, 0.0, 7.0);
            sum += specular_read(light, select(level, 0.0, count == 1u)) * facing;
            total += facing;
        }
    }
    textureStore(specular_out, vec2i(id.xy), id.z + specular_level.first_face, vec4f(sum / max(total, 0.0001), 1.0));
}
