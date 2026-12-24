struct LensRow {
    vignette_color: vec3f,
    vignette: f32,
    vignette_center: vec2f,
    vignette_start: f32,
    vignette_end: f32,
    distortion_center: vec2f,
    distortion: f32,
    distortion_edge: f32,
    part: vec4f,
    aspect: f32,
    vignette_round: f32,
    distortion_scale: f32,
    fringes: f32,
    fringe_samples: u32,
    spare: u32,
    distortion_stretch: vec2f,
    fringe_inside: vec4f,
    fringe_middle: vec4f,
    fringe_outside: vec4f,
}

@group(0) @binding(5) var<uniform> lens: LensRow;

fn lens_whole(uv: vec2f) -> vec2f {
    return lens.part.xy + uv * lens.part.zw;
}

fn lens_own(whole: vec2f) -> vec2f {
    return (whole - lens.part.xy) / lens.part.zw;
}

fn lens_bent(uv: vec2f) -> vec2f {
    if lens.distortion == 0.0 && lens.distortion_edge == 0.0 && lens.distortion_scale == 1.0 {
        return uv;
    }
    let stretch = vec2f(lens.aspect, 1.0);
    let away = (lens_whole(uv) - lens.distortion_center) * 2.0 * stretch;
    let r = dot(away, away) / dot(stretch, stretch);
    let bend = 1.0 + r * (lens.distortion + lens.distortion_edge * r) * lens.distortion_stretch;
    return lens_own(lens.distortion_center + away * bend / max(lens.distortion_scale, 0.01) * 0.5 / stretch);
}

fn lens_covers(uv: vec2f) -> f32 {
    let edge = min(uv, 1.0 - uv);
    return select(0.0, 1.0, min(edge.x, edge.y) >= 0.0);
}

fn lens_hue(t: f32) -> vec3f {
    let first = mix(lens.fringe_inside.rgb, lens.fringe_middle.rgb, saturate(t * 2.0));
    return mix(first, lens.fringe_outside.rgb, saturate(t * 2.0 - 1.0));
}

fn lens_shaded(color: vec3f, uv: vec2f) -> vec3f {
    if lens.vignette <= 0.0 {
        return color;
    }
    let stretch = mix(vec2f(1.0), vec2f(lens.aspect, 1.0), saturate(lens.vignette_round));
    let away = length((lens_whole(uv) - lens.vignette_center) * 2.0 * stretch) / length(stretch);
    let dark = smoothstep(lens.vignette_start, max(lens.vignette_end, lens.vignette_start + 0.001), away) * saturate(lens.vignette);
    return mix(color, lens.vignette_color, dark);
}
