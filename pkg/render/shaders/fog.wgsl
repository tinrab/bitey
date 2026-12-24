struct FogTerms {
    color: vec3f,
    density: f32,
    falloff: f32,
    start: f32,
    end: f32,
    shape: f32,
    sun: vec3f,
    sharpness: f32,
    sun_direction: vec3f,
    fades: vec3f,
}

const FOG_SQUARED: f32 = 1.0;
const FOG_LINEAR: f32 = 2.0;

fn fog_amount(fog: FogTerms, eye_height: f32, rise: f32, reach: f32) -> f32 {
    let travelled = max(reach - fog.start, 0.0);
    var thick = 1.0;
    if (fog.falloff > 0.0) {
        let base = exp(-clamp(fog.falloff * (eye_height + rise * min(fog.start, reach)), -40.0, 40.0));
        let slope = fog.falloff * rise * travelled;
        var share = 1.0;
        if (abs(slope) > 0.0001) {
            share = (1.0 - exp(-clamp(slope, -40.0, 40.0))) / slope;
        }
        thick = base * share;
    }
    if (fog.shape == FOG_LINEAR) {
        return saturate(travelled / max(fog.end - fog.start, 0.0001) * thick);
    }
    let depth = min(fog.density * travelled * thick, 60.0);
    return 1.0 - exp(-select(depth, min(depth * depth, 60.0), fog.shape == FOG_SQUARED));
}

fn fog_light(fog: FogTerms, direction: vec3f) -> vec3f {
    return fog.color + fog.sun * pow(max(dot(direction, fog.sun_direction), 0.0), fog.sharpness);
}

fn fog_over(fog: FogTerms, color: vec4f, eye_height: f32, direction: vec3f, reach: f32) -> vec4f {
    let left = pow(vec3f(max(1.0 - fog_amount(fog, eye_height, direction.y, reach), 0.0000001)), fog.fades);
    return vec4f(mix(fog_light(fog, direction) * color.a, color.rgb, left), color.a);
}
