const DEPTH_SLACK: f32 = 1.0001;

struct ScreenBox {
    low: vec2f,
    high: vec2f,
    nearest: f32,
    crosses: bool,
}

fn sphere_outside(plane: vec4f, sphere: vec4f) -> bool {
    return dot(plane.xyz, sphere.xyz) + plane.w < -sphere.w;
}

fn box_on_screen(center: vec3f, radius: f32, to_clip: mat4x4f) -> ScreenBox {
    var box = ScreenBox(vec2f(1.0e30), vec2f(-1.0e30), 0.0, false);
    for (var i = 0u; i < 8u; i++) {
        let side = vec3f(vec3u(i, i >> 1u, i >> 2u) & vec3u(1u)) * 2.0 - 1.0;
        let clip = to_clip * vec4f(center + side * radius, 1.0);
        if clip.w <= 0.00001 || clip.z >= clip.w {
            box.crosses = true;
            return box;
        }
        let point = clip.xyz / clip.w;
        box.low = min(box.low, point.xy);
        box.high = max(box.high, point.xy);
        box.nearest = max(box.nearest, point.z);
    }
    return box;
}

fn box_first(box: ScreenBox, size: vec2f) -> vec2u {
    let corner = vec2f(box.low.x * 0.5 + 0.5, 0.5 - box.high.y * 0.5) * size - 1.0;
    return vec2u(clamp(corner, vec2f(0.0), size - 1.0)) >> vec2u(1u);
}

fn box_last(box: ScreenBox, size: vec2f) -> vec2u {
    let corner = vec2f(box.high.x * 0.5 + 0.5, 0.5 - box.low.y * 0.5) * size + 1.0;
    return vec2u(clamp(corner, vec2f(0.0), size - 1.0)) >> vec2u(1u);
}

fn box_behind(box: ScreenBox, farthest: f32) -> bool {
    return box.nearest * DEPTH_SLACK < farthest;
}
