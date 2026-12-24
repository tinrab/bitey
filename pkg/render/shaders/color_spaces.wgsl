fn to_linear(c: vec3f) -> vec3f {
    return select(pow((c + 0.055) / 1.055, vec3f(2.4)), c / 12.92, c <= vec3f(0.04045));
}

fn to_srgb(c: vec3f) -> vec3f {
    return select(1.055 * pow(max(c, vec3f(0.0)), vec3f(1.0 / 2.4)) - 0.055, c * 12.92, c <= vec3f(0.0031308));
}

fn to_oklab(c: vec3f) -> vec3f {
    let l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
    let m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
    let s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
    let k = pow(max(vec3f(l, m, s), vec3f(0.0)), vec3f(1.0 / 3.0));
    return vec3f(
        0.2104542553 * k.x + 0.7936177850 * k.y - 0.0040720468 * k.z,
        1.9779984951 * k.x - 2.4285922050 * k.y + 0.4505937099 * k.z,
        0.0259040371 * k.x + 0.7827717662 * k.y - 0.8086757660 * k.z,
    );
}

fn from_oklab(c: vec3f) -> vec3f {
    let l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
    let m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
    let s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
    let k = vec3f(l * l * l, m * m * m, s * s * s);
    return max(vec3f(
        4.0767416621 * k.x - 3.3077115913 * k.y + 0.2309699292 * k.z,
        -1.2684380046 * k.x + 2.6097574011 * k.y - 0.3413193965 * k.z,
        -0.0041960863 * k.x - 0.7034186147 * k.y + 1.7076147010 * k.z,
    ), vec3f(0.0));
}

fn hue_of(c: vec3f, high: f32, span: f32) -> f32 {
    if span < 0.00001 {
        return -1.0;
    }
    var hue = 0.0;
    if high == c.r {
        hue = (c.g - c.b) / span;
    } else if high == c.g {
        hue = (c.b - c.r) / span + 2.0;
    } else {
        hue = (c.r - c.g) / span + 4.0;
    }
    return fract(hue / 6.0);
}

fn hue_color(hue: f32) -> vec3f {
    return clamp(abs(fract(vec3f(hue, hue + 2.0 / 3.0, hue + 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, vec3f(0.0), vec3f(1.0));
}

fn to_polar(c: vec3f, space: u32) -> vec3f {
    if space <= 4u {
        let lab = to_oklab(to_linear(c));
        let chroma = length(lab.yz);
        return vec3f(select(fract(atan2(lab.z, lab.y) / 6.2831853), -1.0, chroma < 0.0004), chroma, lab.x);
    }
    let high = max(c.r, max(c.g, c.b));
    let low = min(c.r, min(c.g, c.b));
    let span = high - low;
    let hue = hue_of(c, high, span);
    if space <= 6u {
        let light = (high + low) * 0.5;
        return vec3f(hue, span / max(1.0 - abs(2.0 * light - 1.0), 0.00001), light);
    }
    return vec3f(hue, span / max(high, 0.00001), high);
}

fn from_polar(c: vec3f, space: u32) -> vec3f {
    if space <= 4u {
        let angle = c.x * 6.2831853;
        return from_oklab(vec3f(c.z, c.y * cos(angle), c.y * sin(angle)));
    }
    let pure = hue_color(c.x);
    if space <= 6u {
        return to_linear(c.z + c.y * (pure - 0.5) * (1.0 - abs(2.0 * c.z - 1.0)));
    }
    return to_linear(c.z * mix(vec3f(1.0), pure, c.y));
}

fn mix_colors(a: vec4f, b: vec4f, t: f32, space: u32) -> vec4f {
    let alpha = mix(a.a, b.a, t);
    if alpha <= 0.0 {
        return vec4f(0.0);
    }
    let k = t * b.a / alpha;
    if space == 0u {
        return vec4f(from_oklab(mix(to_oklab(to_linear(a.rgb)), to_oklab(to_linear(b.rgb)), k)), alpha);
    }
    if space == 1u {
        return vec4f(to_linear(mix(a.rgb, b.rgb, k)), alpha);
    }
    if space == 2u {
        return vec4f(mix(to_linear(a.rgb), to_linear(b.rgb), k), alpha);
    }
    var from_c = to_polar(a.rgb, space);
    var to_c = to_polar(b.rgb, space);
    if from_c.x < 0.0 {
        from_c.x = max(to_c.x, 0.0);
    }
    if to_c.x < 0.0 {
        to_c.x = from_c.x;
    }
    var turn = to_c.x - from_c.x;
    turn -= round(turn);
    if (space & 1u) == 0u {
        turn += select(-1.0, 1.0, turn <= 0.0);
    }
    let mixed = vec3f(fract(from_c.x + turn * k), mix(from_c.yz, to_c.yz, k));
    return vec4f(from_polar(mixed, space), alpha);
}
