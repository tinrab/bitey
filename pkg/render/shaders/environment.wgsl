#import bitey::core
#import bitey::turn
#import bitey::spline
#import bitey::tables

struct EnvironmentLight {
    harmonics: array<vec4f, 9>,
    sun: vec4f,
    sun_light: vec4f,
    strength: f32,
    levels: f32,
    ready: f32,
    glass_levels: f32,
    turn: vec4f,
}

@group(2) @binding(0) var<uniform> environment_light: EnvironmentLight;
@group(2) @binding(1) var environment_specular: texture_cube<f32>;
@group(2) @binding(3) var environment_sampler: sampler;
@group(2) @binding(5) var screen_picture: texture_2d<f32>;
#if !NARROW
@group(2) @binding(13) var screen_reflections: texture_2d<f32>;
#endif

fn environment_ready() -> bool {
    return environment_light.ready > 0.0;
}

fn environment_irradiance(normal: vec3f) -> vec3f {
    let d = turned(environment_light.turn, normal);
    var sum = environment_light.harmonics[0].rgb;
    sum += environment_light.harmonics[1].rgb * d.y;
    sum += environment_light.harmonics[2].rgb * d.z;
    sum += environment_light.harmonics[3].rgb * d.x;
    sum += environment_light.harmonics[4].rgb * (d.x * d.y);
    sum += environment_light.harmonics[5].rgb * (d.y * d.z);
    sum += environment_light.harmonics[6].rgb * (3.0 * d.z * d.z - 1.0);
    sum += environment_light.harmonics[7].rgb * (d.x * d.z);
    sum += environment_light.harmonics[8].rgb * (d.x * d.x - d.y * d.y);
    sum = max(sum, vec3f(0.0)) + environment_light.sun_light.rgb * max(dot(d, environment_light.sun.xyz), 0.0);
    return sum * environment_light.strength;
}

fn environment_average() -> vec3f {
    return max(environment_light.harmonics[0].rgb + environment_light.sun_light.rgb * 0.25, vec3f(0.0)) * environment_light.strength;
}

fn environment_reflection(way: vec3f, roughness: f32) -> vec3f {
    let direction = turned(environment_light.turn, way);
    let level = sqrt(clamp(roughness, 0.0, 1.0)) * (environment_light.levels - 1.0);
    return textureSampleLevel(environment_specular, environment_sampler, vec3f(direction.x, direction.y, -direction.z), level).rgb * environment_light.strength;
}

fn environment_brdf(n_dot_v: f32, roughness: f32) -> vec2f {
    return textureSampleLevel(light_tables, environment_sampler, gloss_table_at(vec2f(n_dot_v, roughness)), 0.0).rg;
}

fn screen_open(pixel: vec2f) -> f32 {
    let last = vec2i(textureDimensions(screen_picture)) - 1;
    return textureLoad(screen_picture, clamp(vec2i(pixel), vec2i(0), last), 0).r;
}

fn screen_reflection(pixel: vec2f) -> vec4f {
#if NARROW
    return vec4f(0.0);
#else
    let size = vec2i(textureDimensions(screen_reflections));
    if size.x <= 1 {
        return vec4f(0.0);
    }
    var sum = vec4f(0.0);
    var whole = 0.0;
    let own = floor(textureLoad(screen_reflections, clamp(vec2i(pixel), vec2i(0), size - 1), 0).a);
    for (var k = 0; k < 9; k += 1) {
        let at = clamp(vec2i(pixel) + vec2i(k % 3, k / 3) - 1, vec2i(0), size - 1);
        let seen = textureLoad(screen_reflections, at, 0);
        if seen.a >= 0.0 && abs(floor(seen.a) - own) < 1.5 {
            sum += vec4f(seen.rgb, 1.0) * (fract(seen.a) / 0.99);
            whole += 1.0;
        }
    }
    if sum.a <= 0.0 {
        return vec4f(0.0);
    }
    return vec4f(sum.rgb / (sum.a * stored_exposure()), sum.a / whole);
#endif
}

fn glass_at(uv: vec2f, level: f32) -> vec3f {
    let size = vec2f(textureDimensions(screen_picture));
    let whole = max(floor(size * exp2(-floor(level))), vec2f(1.0));
    let s = spline_at(clamp(uv, vec2f(0.001), vec2f(0.999)), whole);
    let upper = mix(textureSampleLevel(screen_picture, environment_sampler, vec2f(s.b.x, s.a.y), level).rgb, textureSampleLevel(screen_picture, environment_sampler, s.a, level).rgb, s.first.x);
    let lower = mix(textureSampleLevel(screen_picture, environment_sampler, s.b, level).rgb, textureSampleLevel(screen_picture, environment_sampler, vec2f(s.a.x, s.b.y), level).rgb, s.first.x);
    return mix(lower, upper, s.first.y) / stored_exposure();
}

fn glass_behind(uv: vec2f, across: vec2f, down: vec2f, roughness: f32) -> vec3f {
    let size = vec2f(textureDimensions(screen_picture));
    let rough = clamp(roughness, 0.0, 1.0);
    let frosted = min(sqrt(rough) * (environment_light.glass_levels - 1.0), log2(max(160.0 * rough * rough, 1.0)));
    let a = length(across * size);
    let b = length(down * size);
    let long = select(down, across, a > b) * size;
    let reach = max(max(a, b), 1.0);
    let width = max(min(a, b), 1.0);
    let along = select(vec2f(1.0, 0.0), long / max(length(long), 0.0001), length(long) > 0.0001);
    let level = min(max(frosted, log2(max(reach * 0.25, width * 0.5))), max(environment_light.glass_levels - 1.0, 0.0));
    if level >= 1.0 && reach <= exp2(level) {
        return glass_at(uv, level);
    }
    let side = vec2f(-along.y, along.x) * width / size;
    let ahead = along * reach / size;
    var sum = glass_at(uv - ahead * 0.375 - side * 0.125, level);
    sum += glass_at(uv - ahead * 0.125 + side * 0.375, level);
    sum += glass_at(uv + ahead * 0.125 - side * 0.375, level);
    sum += glass_at(uv + ahead * 0.375 + side * 0.125, level);
    return sum * 0.25;
}
