#import bitey::core
#import bitey::light_rows
#import bitey::noise

@group(1) @binding(9) var light_depths: texture_depth_2d;

fn contact_depth(depth: f32) -> f32 {
    let lens = view.view_to_clip;
    if lens[3].w == 0.0 {
        return view.near / max(depth, 0.0000001);
    }
    return (lens[3].z - depth) / lens[2].z;
}

fn contact_open(position: vec3f, normal: vec3f, to_light: vec3f, away: f32, pixel: vec2f) -> f32 {
    let size = textureDimensions(light_depths);
    if size.x <= 1u {
        return 1.0;
    }
    let depth = light_depth(position);
    let reach = min(light_params.tiles.x * max(1.0, depth * 0.1), away * 0.9);
    let start = position + normal * depth * 0.001;
    let first = view.world_to_clip * vec4f(start, 1.0);
    let last = view.world_to_clip * vec4f(start + to_light * reach, 1.0);
    if last.w <= 0.0001 || first.w <= 0.0001 || reach <= 0.0 {
        return 1.0;
    }
    let near = light_depth(start);
    let far = light_depth(start + to_light * reach);
    let thick = reach * light_params.contact.y;
    let steps = u32(light_params.contact.x);
    let jitter = pixel_noise(pixel);
    var hidden = 0.0;
    for (var i = 0u; i < steps; i += 1u) {
        let t = (f32(i) + jitter + 0.25) / f32(steps);
        let clip = mix(first, last, t);
        let point = clip.xy / clip.w;
        if any(abs(point) >= vec2f(1.0)) {
            break;
        }
        let spot = vec2i(vec2f(point.x * 0.5 + 0.5, 0.5 - point.y * 0.5) * vec2f(size));
        let raw = textureLoad(light_depths, clamp(spot, vec2i(0), vec2i(size) - 1), 0);
        if raw <= 0.0 {
            continue;
        }
        let seen = contact_depth(raw);
        let ray = mix(near, far, t);
        let behind = ray - seen;
        let least = ray * 0.0015 + reach * 0.01;
        if behind > least && behind < thick {
            let sure = smoothstep(least, least + thick * 0.12, behind) * (1.0 - smoothstep(thick * 0.6, thick, behind));
            hidden = max(hidden, sure * (1.0 - smoothstep(0.6, 1.0, t)));
            if hidden > 0.98 {
                break;
            }
        }
    }
    return 1.0 - hidden;
}
