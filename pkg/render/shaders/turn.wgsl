fn turned(turn: vec4f, v: vec3f) -> vec3f {
    let side = 2.0 * cross(turn.xyz, v);
    return v + turn.w * side + cross(turn.xyz, side);
}
