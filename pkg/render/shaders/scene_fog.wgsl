#import bitey::core
#import bitey::environment
#import bitey::fog
#import bitey::scene_air

@group(2) @binding(10) var scene_volume: texture_3d<f32>;
@group(2) @binding(4) var<uniform> scene_air: SceneAir;
@group(2) @binding(2) var scene_haze: texture_3d<f32>;

fn scene_fog(color: vec4f, position: vec3f) -> vec4f {
    if scene_air.any <= 0.0 {
        return color;
    }
    let forward = -vec3f(view.world_to_view[0].z, view.world_to_view[1].z, view.world_to_view[2].z);
    let from_eye = position - view.eye;
    let ahead = dot(from_eye, forward);
    var direction = forward;
    var reach = ahead - max(view.near, 0.0);
    if view.view_to_clip[3].w == 0.0 {
        let away = length(from_eye);
        direction = from_eye / max(away, 0.0001);
        reach = away * (1.0 - view.near / max(ahead, 0.0001));
    }
    reach = max(reach, 0.0);
    let clip = view.world_to_clip * vec4f(position, 1.0);
    let spot = clip.xy / max(clip.w, 0.0001);
    let uv = vec2f(spot.x * 0.5 + 0.5, 0.5 - spot.y * 0.5);
    var out = color;
    if scene_air.haze_reach > 0.0 {
        let haze = air_volume_at(scene_haze, environment_sampler, uv, sqrt(reach / scene_air.haze_reach), scene_air.haze_slices);
        out = vec4f(out.rgb * haze.a + haze.rgb * (out.a / stored_exposure()), out.a);
    }
    if scene_air.fog_on > 0.0 {
        let start = position - direction * reach;
        let fog = FogTerms(view.fog_color, view.fog_density, view.fog_falloff, view.fog_start, scene_air.fog_end, scene_air.fog_shape, scene_air.fog_sun, scene_air.fog_sharpness, scene_air.sun, scene_air.fog_fades);
        out = fog_over(fog, out, start.y, direction, reach);
    }
    if scene_air.volume_slices > 0.0 {
        let along = (ahead - scene_air.volume_near) / (scene_air.volume_reach - scene_air.volume_near);
        let volume = air_volume_at(scene_volume, environment_sampler, uv, sqrt(max(along, 0.0)), scene_air.volume_slices);
        out = vec4f(out.rgb * volume.a + volume.rgb * (out.a / stored_exposure()), out.a);
    }
    return out;
}

fn pixel_fog(color: vec4f, position: vec4f) -> vec4f {
    if scene_air.any <= 0.0 {
        return color;
    }
    return scene_fog(color, world_at(position.xy * view.texel, position.z));
}
