const LETTER_REACH: f32 = 8.0;

fn letter_footprint(across: vec2f, down: vec2f) -> f32 {
    return clamp(sqrt((dot(across, across) + dot(down, down)) * 0.5), 0.0001, 64.0);
}

fn letter_cover(value: f32, footprint: f32, grow: f32, soft: f32) -> f32 {
    let distance = (value - 0.5) * 2.0 * LETTER_REACH + grow;
    if soft > footprint {
        return smoothstep(-soft, soft, distance);
    }
    return clamp(distance / footprint + 0.5, 0.0, 1.0);
}

fn letter_ink(cover: f32, color: vec3f) -> f32 {
    let light = sqrt(clamp(dot(color, vec3f(0.2126, 0.7152, 0.0722)), 0.0, 1.0));
    let thick = 1.0 - pow(1.0 - cover, 1.45);
    let thin = pow(cover, 1.2);
    return mix(thick, thin, light);
}
