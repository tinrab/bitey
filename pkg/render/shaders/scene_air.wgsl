#import bitey::spline

struct SceneAir {
    sun: vec3f,
    haze_reach: f32,
    fog_sun: vec3f,
    fog_sharpness: f32,
    fog_end: f32,
    fog_shape: f32,
    fog_on: f32,
    any: f32,
    volume_near: f32,
    volume_reach: f32,
    volume_slices: f32,
    haze_slices: f32,
    fog_fades: vec3f,
    spare: f32,
}

fn air_volume_at(volume: texture_3d<f32>, smooth_sampler: sampler, uv: vec2f, part: f32, slices: f32) -> vec4f {
    let along = saturate(part) * slices;
    let z = (max(along, 1.0) - 0.5) / slices;
    let s = spline_at(uv, vec2f(textureDimensions(volume).xy));
    let upper = mix(textureSampleLevel(volume, smooth_sampler, vec3f(s.b.x, s.a.y, z), 0.0), textureSampleLevel(volume, smooth_sampler, vec3f(s.a, z), 0.0), s.first.x);
    let lower = mix(textureSampleLevel(volume, smooth_sampler, vec3f(s.b, z), 0.0), textureSampleLevel(volume, smooth_sampler, vec3f(s.a.x, s.b.y, z), 0.0), s.first.x);
    let seen = mix(lower, upper, s.first.y);
    return mix(vec4f(0.0, 0.0, 0.0, 1.0), seen, min(along, 1.0));
}
