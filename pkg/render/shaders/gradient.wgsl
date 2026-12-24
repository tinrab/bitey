#import bitey::color_spaces

fn gradient_number(at: u32) -> f32 {
    return bitcast<f32>(overlay_words[at]);
}

fn gradient_axis(at: u32, local: vec2f, half_size: vec2f) -> vec2f {
    let head = overlay_words[at];
    let kind = head & 255u;
    let center = (vec2f(gradient_number(at + 4u), gradient_number(at + 5u)) * 2.0 - 1.0) * half_size;
    let size = vec2f(gradient_number(at + 6u), gradient_number(at + 7u));
    if kind == 0u {
        let way = vec2f(sin(size.x), -cos(size.x));
        let long = max(dot(abs(way), half_size) * 2.0, 0.0001);
        return vec2f(dot(local, way) / long + 0.5, long);
    }
    let away = local - center;
    if kind == 2u {
        return vec2f(fract((atan2(away.x, -away.y) - size.x) / 6.2831853), 1.0);
    }
    let low = abs(center + half_size);
    let high = abs(half_size - center);
    let near = min(low, high);
    let far = max(low, high);
    let circle = (head & 0x10000u) != 0u;
    var reach = size;
    switch head >> 24u {
        case 0u: {
            reach = select(near, vec2f(min(near.x, near.y)), circle);
        }
        case 1u: {
            reach = select(far, vec2f(max(far.x, far.y)), circle);
        }
        case 2u: {
            reach = select(near * 1.41421356, vec2f(length(near)), circle);
        }
        case 3u: {
            reach = select(far * 1.41421356, vec2f(length(far)), circle);
        }
        default: {
        }
    }
    reach = max(reach, vec2f(0.0001));
    return vec2f(length(away / reach), reach.x);
}

fn gradient_layer(at: u32, local: vec2f, half_size: vec2f) -> vec4f {
    let count = overlay_words[at + 1u];
    if count == 0u {
        return vec4f(0.0);
    }
    let head = overlay_words[at];
    let axis = gradient_axis(at, local, half_size);
    var t = axis.x;
    let first = at + 8u;
    let last = first + (count - 1u) * 4u;
    var from_at = gradient_number(first + 1u) + gradient_number(first + 2u) / axis.y;
    if (head & 0x20000u) != 0u {
        let to_at = gradient_number(last + 1u) + gradient_number(last + 2u) / axis.y;
        let span = to_at - from_at;
        if span > 0.00001 {
            t = from_at + fract((t - from_at) / span) * span;
        }
    }
    var from_color = unpack4x8unorm(overlay_words[first]);
    if t <= from_at {
        return vec4f(to_linear(from_color.rgb), from_color.a);
    }
    for (var stop = first + 4u; stop <= last; stop += 4u) {
        let to_at = max(from_at, gradient_number(stop + 1u) + gradient_number(stop + 2u) / axis.y);
        let to_color = unpack4x8unorm(overlay_words[stop]);
        if t < to_at {
            var share = (t - from_at) / (to_at - from_at);
            let hint = gradient_number(stop - 1u);
            if hint != 0.5 {
                share = pow(share, log(0.5) / log(hint));
            }
            return mix_colors(from_color, to_color, share, (head >> 8u) & 255u);
        }
        from_at = to_at;
        from_color = to_color;
    }
    return vec4f(to_linear(from_color.rgb), from_color.a);
}

fn gradient_color(start: u32, local: vec2f, half_size: vec2f) -> vec4f {
    var out = vec4f(0.0);
    var at = start;
    for (var i = 0; i < 16; i += 1) {
        if at == 0u || out.a > 0.999 {
            break;
        }
        let layer = gradient_layer(at, local, half_size);
        out += vec4f(layer.rgb * layer.a, layer.a) * (1.0 - out.a);
        at = overlay_words[at + 2u];
    }
    return out;
}
