const EQUIRECT_PI: f32 = 3.14159265358979;

fn equirect_uv(direction: vec3f) -> vec2f {
    return vec2f(atan2(direction.x, -direction.z) / (2.0 * EQUIRECT_PI) + 0.5, acos(clamp(direction.y, -1.0, 1.0)) / EQUIRECT_PI);
}

fn equirect_direction(uv: vec2f) -> vec3f {
    let turn = (uv.x - 0.5) * 2.0 * EQUIRECT_PI;
    let polar = uv.y * EQUIRECT_PI;
    return vec3f(sin(polar) * sin(turn), cos(polar), -sin(polar) * cos(turn));
}
