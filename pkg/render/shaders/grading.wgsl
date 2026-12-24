struct Grade {
    balance_r: vec4f,
    balance_g: vec4f,
    balance_b: vec4f,
    saturation: vec4f,
    contrast: vec4f,
    gamma: vec4f,
    gain: vec4f,
    lift: vec4f,
}

@group(0) @binding(4) var<uniform> grade: Grade;

const GRADE_LUMINANCE: vec3f = vec3f(0.2126, 0.7152, 0.0722);
const GRADE_GREY: f32 = 0.18;

fn graded(source: vec3f) -> vec3f {
    var color = max(vec3f(dot(grade.balance_r.rgb, source), dot(grade.balance_g.rgb, source), dot(grade.balance_b.rgb, source)), vec3f(0.0));
    let light = dot(color, GRADE_LUMINANCE);
    let low = grade.balance_r.w;
    let high = max(grade.balance_g.w, low);
    let dark = 1.0 - smoothstep(low * 0.5, low * 1.5 + 0.0001, light);
    let bright = smoothstep(high * 0.75, high * 1.25 + 0.0001, light) * (1.0 - dark);
    let share = vec3f(dark, 1.0 - dark - bright, bright);
    color = max(mix(vec3f(light), color, dot(share, grade.saturation.xyz)), vec3f(0.0));
    color = GRADE_GREY * pow(color / GRADE_GREY, vec3f(dot(share, grade.contrast.xyz)));
    color = max(color * dot(share, grade.gain.xyz) + dot(share, grade.lift.xyz), vec3f(0.0));
    return pow(color, vec3f(1.0 / max(dot(share, grade.gamma.xyz), 0.01)));
}

fn graded_light(color: vec3f) -> vec3f {
    return max(mix(vec3f(dot(color, GRADE_LUMINANCE)), color, grade.balance_b.w), vec3f(0.0));
}

fn graded_display(color: vec3f, peak: f32) -> vec3f {
    return min(graded_light(color), vec3f(peak));
}
