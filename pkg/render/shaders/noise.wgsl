fn pixel_noise(pixel: vec2f) -> f32 {
    return fract(52.9829189 * fract(dot(pixel, vec2f(0.06711056, 0.00583715))));
}

fn mixed_bits(value: u32) -> u32 {
    let state = value * 747796405u + 2891336453u;
    let word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

fn noise_hash(cell: vec3i) -> f32 {
    let at = vec3u(cell & vec3i(255));
    var h = (at.x * 1597334677u) ^ (at.y * 3812015801u) ^ (at.z * 2798796415u);
    h = (h ^ (h >> 15u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32((h ^ (h >> 16u)) >> 8u) / 16777215.0;
}

fn noise_smooth(p: vec3f) -> f32 {
    let base = floor(p);
    let cell = vec3i(base);
    let f = p - base;
    let t = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    let a = mix(noise_hash(cell), noise_hash(cell + vec3i(1, 0, 0)), t.x);
    let b = mix(noise_hash(cell + vec3i(0, 1, 0)), noise_hash(cell + vec3i(1, 1, 0)), t.x);
    let c = mix(noise_hash(cell + vec3i(0, 0, 1)), noise_hash(cell + vec3i(1, 0, 1)), t.x);
    let d = mix(noise_hash(cell + vec3i(0, 1, 1)), noise_hash(cell + vec3i(1, 1, 1)), t.x);
    return mix(mix(a, b, t.y), mix(c, d, t.y), t.z);
}

fn noise_clouds(p: vec3f) -> f32 {
    return noise_smooth(p) * 0.55 + noise_smooth(p * 2.0) * 0.3 + noise_smooth(p * 4.0) * 0.15;
}
