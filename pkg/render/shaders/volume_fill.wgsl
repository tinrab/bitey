#import bitey::core
#import bitey::light
#import bitey::environment
#import bitey::volume_row
#import bitey::noise

struct FogBoxRow {
    row_x: vec4f,
    row_y: vec4f,
    row_z: vec4f,
    color: vec3f,
    density: f32,
    glow: vec3f,
    soft: f32,
    drift: vec3f,
    noise: f32,
    image_drift: vec3f,
    noise_size: f32,
    ball: u32,
    image: u32,
    image_slices: u32,
    image_edge: f32,
}

@group(3) @binding(0) var<uniform> volume: VolumeRow;
@group(3) @binding(1) var<storage, read> fog_boxes: array<FogBoxRow>;
@group(3) @binding(2) var volume_out: texture_storage_3d<rgba16float, write>;
#if KEEPS
@group(3) @binding(3) var volume_before: texture_3d<f32>;
#endif

struct VolumeMedium {
    scatters: vec3f,
    stops: f32,
    glow: vec3f,
}

fn volume_clouded(density: f32, noise: f32, p: vec3f) -> f32 {
    if noise <= 0.0 {
        return density;
    }
    let cloud = smoothstep(0.3, 0.7, noise_clouds(p)) * 2.0;
    return density * mix(1.0, cloud, noise);
}

fn volume_picture(row: FogBoxRow, place: vec3f) -> f32 {
    let at = fract(place + row.image_drift);
    let slices = i32(row.image_slices);
    let along = at.z * f32(slices) - 0.5;
    let base = floor(along);
    let low = (i32(base) + slices) % slices;
    let high = (low + 1) % slices;
    let y = clamp(at.y, row.image_edge, 1.0 - row.image_edge);
    let a = texture_color_at(row.image, vec2f(at.x, (f32(low) + y) / f32(slices)), 0.0).r;
    let b = texture_color_at(row.image, vec2f(at.x, (f32(high) + y) / f32(slices)), 0.0).r;
    return mix(a, b, along - base);
}

fn volume_medium(p: vec3f) -> VolumeMedium {
    var out: VolumeMedium;
    var density = volume.density;
    if density > 0.0 {
        density *= exp(-max(volume.falloff * (p.y - volume.height), 0.0));
        density = volume_clouded(density, volume.noise, (p - volume.drift) / volume.noise_size);
    }
    out.stops = density;
    out.scatters = volume.color * (density * (1.0 - volume.absorbs));
    out.glow = vec3f(0.0);
    for (var i = 0u; i < volume.boxes; i += 1u) {
        let row = fog_boxes[i];
        let at = vec4f(p, 1.0);
        let inside = vec3f(dot(row.row_x, at), dot(row.row_y, at), dot(row.row_z, at));
        let away = abs(inside);
        let edge = 0.5 - select(max(away.x, max(away.y, away.z)), length(inside), row.ball != 0u);
        if edge <= 0.0 {
            continue;
        }
        var share = smoothstep(0.0, max(row.soft * 0.5, 0.0001), edge);
        if row.image_slices > 0u {
            share *= volume_picture(row, inside + 0.5);
        }
        let here = volume_clouded(row.density * share, row.noise, (p - row.drift) / row.noise_size);
        out.stops += here;
        out.scatters += row.color * (here * (1.0 - volume.absorbs));
        out.glow += row.glow * here;
    }
    return out;
}

fn volume_phase(cosine: f32) -> f32 {
    let g = volume.lean;
    let base = max(1.0 + g * g - 2.0 * g * cosine, 0.0001);
    return (1.0 - g * g) / (12.566371 * base * sqrt(base));
}

fn volume_lighting(p: vec3f, toward_eye: vec3f, depth: f32, pixel: vec2f) -> vec3f {
    var total = light_params.ambient.rgb * volume.ambient;
    if environment_ready() {
        total += environment_average() * volume.ambient;
    }
    if volume.suns > 0.0 {
        for (var i = 0u; i < light_params.counts.x; i += 1u) {
            if (light_layers(light_params.suns[i].x) & view.lit_layers) == 0u {
                continue;
            }
            let sun = sun_in_air(i, p, depth);
            total += sun.radiance * (volume.suns * volume_phase(-dot(toward_eye, sun.to_light)));
        }
    }
    if volume.lamps > 0.0 {
        let cell = light_cell(pixel, depth);
        let across = volume.ray.xy / volume.size.xy * select(1.0, depth, volume.perspective != 0u);
        let wide = max(2.0 * max(across.x, across.y), 0.1);
        for (var i = 0u; i < cell.lights; i += 1u) {
            let index = light_index(cell.first + i);
            if (light_layers(index) & view.lit_layers) == 0u {
                continue;
            }
            let lamp = local_in_air(index, p, wide);
            total += lamp.radiance * (volume.lamps * volume_phase(-dot(toward_eye, lamp.to_light)));
        }
    }
    return total;
}

fn volume_point(uv: vec2f, depth: f32) -> vec3f {
    let low = world_at(uv, 1.0);
    let high = world_at(uv, 0.5);
    let first = light_depth(low);
    let second = light_depth(high);
    return low + (high - low) * ((depth - first) / (second - first));
}

@compute @workgroup_size(4, 4, 4)
fn volume_fill(@builtin(global_invocation_id) id: vec3u) {
    if any(vec3f(id) >= volume.size) {
        return;
    }
    let middle = (vec2f(id.xy) + 0.5) / volume.size.xy;
    var uv = middle;
    var shift = 0.5;
    if volume.history > 0.0 {
        let spread = fract(52.9829189 * fract(dot(vec2f(id.xy), vec2f(0.06711056, 0.00583715))));
        let turn = f32(volume.frame & 1023u);
        shift = fract(spread + turn * 0.61803399);
        uv = (vec2f(id.xy) + fract(0.5 + turn * vec2f(0.75487767, 0.56984029))) / volume.size.xy;
    }
    let depth = volume_depth(volume, f32(id.z) + shift);
    let p = volume_point(uv, depth);
    let medium = volume_medium(p);
    var now = vec4f(medium.glow, medium.stops);
    if medium.stops > 0.0 {
        var toward_eye = vec3f(view.world_to_view[0].z, view.world_to_view[1].z, view.world_to_view[2].z);
        if volume.perspective != 0u {
            toward_eye = normalize(view.eye - p);
        }
        now = vec4f(medium.glow + medium.scatters * volume_lighting(p, toward_eye, depth, uv * view.size), medium.stops);
    }
    now = vec4f(now.rgb * stored_exposure(), now.a);
#if KEEPS
    if volume.history > 0.0 {
        let steady = volume_point(middle, volume_depth(volume, f32(id.z) + 0.5));
        let clip = volume.previous_world_to_clip * vec4f(steady, 1.0);
        let along = (dot(volume.previous_plane, vec4f(steady, 1.0)) - volume.previous_near) / (volume.previous_reach - volume.previous_near);
        if clip.w > 0.0 && along >= 0.0 && along <= 1.0 {
            let spot = clip.xy / clip.w;
            if all(abs(spot) <= vec2f(1.0)) {
                let old = textureSampleLevel(volume_before, clamp_sampler, vec3f(spot.x * 0.5 + 0.5, 0.5 - spot.y * 0.5, sqrt(along)), 0.0);
                now = mix(now, vec4f(old.rgb * (stored_exposure() / stored_before()), old.a), volume.history);
            }
        }
    }
#endif
    textureStore(volume_out, vec3i(id), min(max(now, vec4f(0.0)), vec4f(60000.0)));
}
