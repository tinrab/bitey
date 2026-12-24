#import bitey::screen
#import bitey::effect
#import bitey::fog
#import bitey::scene_air

@group(0) @binding(1) var air_depth: texture_depth_2d;
@group(0) @binding(2) var air_volume: texture_3d<f32>;
@group(0) @binding(3) var air_volume_sampler: sampler;
@group(0) @binding(4) var<uniform> scene_air: SceneAir;

@fragment
fn air_fragment(in: ScreenOut) -> @location(0) vec4f {
    let depth = textureLoad(air_depth, vec2i(in.position.xy), 0);
    if (depth <= 0.0 && (effect.flags & EFFECT_OVER) != 0u) {
        return vec4f(0.0);
    }
    var light = vec3f(0.0);
    var through = 1.0;
    let near_point = effect_world(in.uv, 1.0);
    let direction = effect_direction(in.uv);
    let far_point = effect_world(in.uv, max(depth, 0.0000001));
    if (scene_air.fog_on > 0.0) {
        let fog = FogTerms(effect.fog_color, effect.fog_density, effect.fog_falloff, effect.fog_start, scene_air.fog_end, scene_air.fog_shape, scene_air.fog_sun, scene_air.fog_sharpness, scene_air.sun, scene_air.fog_fades);
        var amount = 0.0;
        if (depth > 0.0) {
            amount = fog_amount(fog, near_point.y, direction.y, distance(far_point, near_point));
        } else if (effect.fog_falloff > 0.0 || (effect.flags & (EFFECT_ATMOSPHERE | EFFECT_ENVIRONMENT)) == 0u || (effect.flags & EFFECT_HIDDEN) != 0u) {
            amount = fog_amount(fog, near_point.y, direction.y, 100000.0);
        }
        light = fog_light(fog, direction) * amount;
        through = 1.0 - amount;
    }
    if (scene_air.volume_slices > 0.0) {
        var part = 1.0;
        if (depth > 0.0) {
            let ahead = -(effect.world_to_view * vec4f(far_point, 1.0)).z;
            part = sqrt(max((ahead - scene_air.volume_near) / (scene_air.volume_reach - scene_air.volume_near), 0.0));
        }
        let seen = air_volume_at(air_volume, air_volume_sampler, in.uv, part, scene_air.volume_slices);
        light = light * seen.a + seen.rgb / effect_stored();
        through *= seen.a;
    }
    return vec4f(light * effect_stored(), 1.0 - through);
}
