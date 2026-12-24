#import bitey::screen
#import bitey::effect

@group(0) @binding(1) var occlusion_depth: texture_depth_2d;

fn occlusion_view_at(at: vec2i) -> vec3f {
    let last = vec2i(textureDimensions(occlusion_depth)) - 1;
    let pixel = clamp(at, vec2i(0), last);
    let depth = max(textureLoad(occlusion_depth, pixel, 0), 0.0000001);
    let point = effect.clip_to_world * vec4f(effect_ndc((vec2f(pixel) + 0.5) * effect.texel), depth, 1.0);
    return (effect.world_to_view * vec4f(point.xyz / point.w, 1.0)).xyz;
}

fn occlusion_slope(before: vec3f, here: vec3f, after: vec3f) -> vec3f {
    let first = here - before;
    let second = after - here;
    let one = dot(first, first);
    let two = dot(second, second);
    if one <= two * 0.0001 {
        return second;
    }
    if two <= one * 0.0001 {
        return first;
    }
    return select(second, first, abs(first.z) < abs(second.z));
}

fn occlusion_acos(x: f32) -> f32 {
    return acos(clamp(x, -1.0, 1.0));
}

@fragment
fn occlusion_fragment(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.position.xy) * 2;
    let last = vec2i(textureDimensions(occlusion_depth)) - 1;
    let depth = textureLoad(occlusion_depth, min(at, last), 0);
    if (depth <= 0.0) {
        return vec4f(1.0);
    }
    let here = occlusion_view_at(at);
    let across = occlusion_slope(occlusion_view_at(at + vec2i(-1, 0)), here, occlusion_view_at(at + vec2i(1, 0)));
    let along = occlusion_slope(occlusion_view_at(at + vec2i(0, 1)), here, occlusion_view_at(at + vec2i(0, -1)));
    let normal = normalize(cross(across, along));
    let orthographic = (effect.flags & EFFECT_ORTHOGRAPHIC) != 0u;
    let view = select(normalize(-here), vec3f(0.0, 0.0, 1.0), orthographic);

    let radius = effect.occlusion_radius;
    let scale = abs(effect.view_to_clip[1].y) * 0.5 * effect.size.y;
    let pixels = min(radius * scale / select(-here.z, 1.0, orthographic), effect.size.y * 0.25);
    if (pixels < 2.0) {
        return vec4f(1.0);
    }
    let cell = (vec2u(in.position.xy) + vec2u(effect.wobble & 3u, (effect.wobble >> 2u) & 3u)) % 4u;
    let turn = f32((cell.x * 4u + ((cell.x ^ cell.y) & 3u) * 5u + cell.y) % 16u) / 16.0;
    let shift = f32((cell.x * 7u + cell.y * 3u + 2u) % 16u) / 16.0;

    let slices = (effect.flags >> 16u) & 15u;
    let steps = (effect.flags >> 20u) & 15u;
    let deeper = vec3f(1.0, 1.0, 1.0 + f32(effect.flags >> 24u) / 85.0);
    var open = 0.0;
    for (var slice = 0u; slice < slices; slice++) {
        let angle = (f32(slice) + turn) * 3.14159265 / f32(slices);
        let way = vec2f(cos(angle), sin(angle));
        let direction = vec3f(way, 0.0);
        let tangent = direction - view * dot(direction, view);
        let axis = normalize(cross(tangent, view));
        let projected = normal - axis * dot(normal, axis);
        let weight = max(length(projected), 0.0001);
        let lean = sign(dot(tangent, projected)) * occlusion_acos(dot(projected, view) / weight);
        var horizon = vec2f(cos(lean - 1.5707963), cos(lean + 1.5707963));
        let floor_ = horizon;
        for (var i = 0u; i < steps; i++) {
            let part = (f32(i) + shift) / f32(steps);
            let offset = way * vec2f(1.0, -1.0) * (part * part * pixels + 1.5);
            for (var side = 0u; side < 2u; side++) {
                let spot = at + vec2i(round(select(offset, -offset, side == 0u)));
                if (any(spot < vec2i(0)) || any(spot > last)) {
                    continue;
                }
                let sample_ = occlusion_view_at(spot);
                let away = sample_ - here;
                let reach = length(away);
                let stretched = away * deeper;
                let fade = clamp(dot(stretched, stretched) / (radius * radius), 0.0, 1.0);
                let height = mix(dot(away, view) / max(reach, 0.00001), floor_[side], fade);
                horizon[side] = max(horizon[side], height);
            }
        }
        let low = lean + max(-occlusion_acos(horizon.x) - lean, -1.5707963);
        let high = lean + min(occlusion_acos(horizon.y) - lean, 1.5707963);
        let first = cos(lean) + 2.0 * low * sin(lean) - cos(2.0 * low - lean);
        let second = cos(lean) + 2.0 * high * sin(lean) - cos(2.0 * high - lean);
        open += weight * 0.25 * (first + second);
    }
    return vec4f(clamp(open / f32(slices), 0.0, 1.0));
}
