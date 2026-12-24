struct MotionRow {
    last_from_now: mat4x4f,
    last_world_to_clip: mat4x4f,
    shutter: f32,
    most: f32,
    samples: u32,
    tiles: i32,
}

fn motion_pixels(now: vec3f, last: vec3f, size: vec2f, shutter: f32, most: f32) -> vec2f {
    if now.z <= 0.0 || last.z <= 0.0 {
        return vec2f(0.0);
    }
    let moved = (now.xy / now.z - last.xy / last.z) * vec2f(0.5, -0.5) * size * shutter;
    let length = length(moved);
    return moved * min(1.0, most / max(length, 0.0001));
}
