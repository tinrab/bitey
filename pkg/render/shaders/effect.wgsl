#import bitey::color_spaces
#import bitey::noise

struct EffectView {
    clip_to_world: mat4x4f,
    world_to_clip: mat4x4f,
    world_to_view: mat4x4f,
    view_to_clip: mat4x4f,
    eye: vec3f,
    near: f32,
    size: vec2f,
    texel: vec2f,
    fog_color: vec3f,
    fog_density: f32,
    fog_falloff: f32,
    fog_start: f32,
    occlusion: f32,
    occlusion_radius: f32,
    bloom: f32,
    bloom_threshold: f32,
    exposure: f32,
    flags: u32,
    sun_direction: vec3f,
    sun_radius: f32,
    sun_color: vec3f,
    environment_strength: f32,
    environment_turn: vec4f,
    bloom_stretch: vec2f,
    bloom_spread: f32,
    bloom_knee: f32,
    jitter: vec2f,
    wobble: u32,
    peak: f32,
    sky_reach: vec2f,
    measured: f32,
    stored_before: f32,
    backdrop: vec4f,
}

const EFFECT_ATMOSPHERE: u32 = 2u;
const EFFECT_ENVIRONMENT: u32 = 4u;
const EFFECT_ORTHOGRAPHIC: u32 = 8u;
const EFFECT_OVER: u32 = 16u;
const EFFECT_HIDDEN: u32 = 32u;
const EFFECT_PAINTED: u32 = 64u;
const EFFECT_OKLAB: u32 = 128u;

@group(0) @binding(0) var<uniform> effect: EffectView;

fn effect_ndc(uv: vec2f) -> vec2f {
    return vec2f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
}

fn effect_source(pixel: vec2i, size: vec2u) -> vec2i {
    let place = (vec2f(pixel) + 0.5) * effect.texel + effect.jitter * vec2f(0.5, -0.5);
    return clamp(vec2i(floor(place * vec2f(size))), vec2i(0), vec2i(size) - 1);
}

fn effect_world(uv: vec2f, depth: f32) -> vec3f {
    let point = effect.clip_to_world * vec4f(effect_ndc(uv), depth, 1.0);
    return point.xyz / point.w;
}

fn effect_direction(uv: vec2f) -> vec3f {
    let turn = transpose(mat3x3f(effect.world_to_view[0].xyz, effect.world_to_view[1].xyz, effect.world_to_view[2].xyz));
    if (effect.flags & EFFECT_ORTHOGRAPHIC) != 0u {
        return normalize(turn * vec3f(0.0, 0.0, -1.0));
    }
    let spot = effect_ndc(uv);
    let lens = effect.view_to_clip;
    return normalize(turn * vec3f((spot.x + lens[2].x) / lens[0].x, (spot.y + lens[2].y) / lens[1].y, -1.0));
}

fn sky_sight(uv: vec2f) -> vec3f {
    if effect.sky_reach.y <= 0.0 {
        return effect_direction(uv);
    }
    let local = vec3f((effect_ndc(uv) - effect.jitter) * effect.sky_reach, -1.0);
    let turn = mat3x3f(effect.world_to_view[0].xyz, effect.world_to_view[1].xyz, effect.world_to_view[2].xyz);
    return normalize(local * turn);
}

fn effect_luminance(color: vec3f) -> f32 {
    return dot(color, vec3f(0.2126, 0.7152, 0.0722));
}

fn effect_finite(color: vec3f) -> vec3f {
    let low = vec3f(select(0.0, -64000.0, (effect.flags & EFFECT_OKLAB) != 0u));
    return min(select(vec3f(0.0), color, color >= low), vec3f(64000.0));
}

fn effect_light(color: vec3f) -> vec3f {
    if (effect.flags & EFFECT_OKLAB) != 0u {
        return effect_finite(from_oklab(color));
    }
    if (effect.flags & EFFECT_PAINTED) == 0u {
        return effect_finite(color);
    }
    return to_linear(effect_finite(color));
}

fn effect_painted(color: vec3f) -> vec3f {
    if (effect.flags & EFFECT_OKLAB) != 0u {
        return to_oklab(color);
    }
    return select(color, to_srgb(color), (effect.flags & EFFECT_PAINTED) != 0u);
}

fn effect_stored() -> f32 {
    if (effect.flags & (EFFECT_PAINTED | EFFECT_OKLAB)) != 0u {
        return 1.0;
    }
    return max(effect.exposure * effect.measured, 0.0000000001);
}

fn effect_stored_before() -> f32 {
    if (effect.flags & (EFFECT_PAINTED | EFFECT_OKLAB)) != 0u {
        return 1.0;
    }
    return max(effect.stored_before, 0.0000000001);
}
