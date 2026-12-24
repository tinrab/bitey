fn packed_normal(packed: vec4f) -> vec3f {
    var n = vec3f(packed.xy, 1.0 - abs(packed.x) - abs(packed.y));
    let fold = saturate(-n.z);
    n.x += select(fold, -fold, n.x >= 0.0);
    n.y += select(fold, -fold, n.y >= 0.0);
    return normalize(n);
}

fn packed_roughness(packed: vec4f) -> f32 {
    return packed.z;
}
