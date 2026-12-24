fn octahedral(e: vec2f) -> vec3f {
    let z = 1.0 - abs(e.x) - abs(e.y);
    let fold = max(-z, 0.0);
    let x = e.x + select(fold, -fold, e.x >= 0.0);
    let y = e.y + select(fold, -fold, e.y >= 0.0);
    return normalize(vec3f(x, y, z));
}

fn read_tangent(word: u32) -> vec4f {
    let x = f32(extractBits(bitcast<i32>(word), 0u, 15u)) / 16383.0;
    let y = f32(extractBits(bitcast<i32>(word), 15u, 15u)) / 16383.0;
    return vec4f(octahedral(vec2f(x, y)), select(1.0, -1.0, (word >> 31u) == 1u));
}
