const CURVE_LUMA: vec3f = vec3f(0.2126, 0.7152, 0.0722);
const CURVE_MIDDLE: f32 = 0.18;
const CURVE_DARKEST: f32 = -10.0;
const CURVE_STOPS: f32 = 16.5;

fn curve_luma(color: vec3f) -> f32 {
    return dot(color, CURVE_LUMA);
}

fn curve_neutral(color: vec3f) -> vec3f {
    let start = 0.8 - 0.04;
    let low = min(color.r, min(color.g, color.b));
    let lift = select(0.04, low - 6.25 * low * low, low < 0.08);
    let shown = color - lift;
    let peak = max(shown.r, max(shown.g, shown.b));
    if peak < start {
        return shown;
    }
    let room = 1.0 - start;
    let pressed = 1.0 - room * room / (peak + room - start);
    let faded = 1.0 - 1.0 / (0.15 * (peak - pressed) + 1.0);
    return mix(shown * (pressed / peak), vec3f(pressed), faded);
}

fn curve_part(away: vec3f, slope: f32, power: f32, size: f32) -> vec3f {
    let steep = away * slope / size;
    return size * steep / pow(vec3f(1.0) + pow(abs(steep), vec3f(power)), vec3f(1.0 / power));
}

fn curve_stops(color: vec3f) -> vec3f {
    let stops = log2(max(color, vec3f(1.0e-10)) / CURVE_MIDDLE);
    return saturate((stops - CURVE_DARKEST) / CURVE_STOPS);
}

fn curve_bend(stops: vec3f, slope: f32, toe: vec2f, shoulder: vec2f) -> vec3f {
    let away = stops - vec3f(-CURVE_DARKEST / CURVE_STOPS);
    let low = curve_part(away, slope, toe.x, toe.y);
    let high = curve_part(away, slope, shoulder.x, shoulder.y);
    return saturate(vec3f(0.5) + select(high, low, away < vec3f(0.0)));
}

fn curve_agx(color: vec3f) -> vec3f {
    let inward = mat3x3f(vec3f(0.8424791, 0.0423282, 0.0423757), vec3f(0.0784336, 0.8784686, 0.0784336), vec3f(0.0792237, 0.0791661, 0.8791430));
    let outward = mat3x3f(vec3f(1.1968790, -0.0528969, -0.0529716), vec3f(-0.0980209, 1.1519031, -0.0980435), vec3f(-0.0990297, -0.0989612, 1.1510737));
    let bent = curve_bend(curve_stops(inward * color), 2.0, vec2f(3.0, 0.5122774), vec2f(3.25, 0.5414642));
    return pow(saturate(outward * bent), vec3f(2.2));
}

fn curve_filmic(color: vec3f) -> vec3f {
    let mixed = mix(color, vec3f(curve_luma(color)), 0.06);
    let bent = curve_bend(curve_stops(mixed), 2.6, vec2f(1.9, 0.5325506), vec2f(2.4, 0.5427925));
    return pow(bent, vec3f(2.2));
}

fn curve_aces(color: vec3f) -> vec3f {
    let inward = mat3x3f(vec3f(0.59719, 0.07600, 0.02840), vec3f(0.35458, 0.90834, 0.13383), vec3f(0.04823, 0.01566, 0.83777));
    let outward = mat3x3f(vec3f(1.60475, -0.10208, -0.00327), vec3f(-0.53108, 1.10813, -0.07276), vec3f(-0.07367, -0.00605, 1.07602));
    let c = inward * color;
    let top = c * (c + 0.0245786) - 0.000090537;
    let bottom = c * (0.983729 * c + 0.4329510) + 0.238081;
    return outward * (top / bottom);
}

fn curve_reinhard(color: vec3f) -> vec3f {
    return color / (color + 1.0);
}

fn curve_luminance(color: vec3f) -> vec3f {
    return color / (1.0 + curve_luma(color));
}

fn curve_soft_part(value: vec3f) -> vec3f {
    return 1.0 - exp(-value * (1.0 + value * (1.0 + 0.5 * value)));
}

fn curve_soft(color: vec3f) -> vec3f {
    let bright = curve_luma(color);
    let blue = (color.b - bright) / 1.8556;
    let red = (color.r - bright) / 1.5748;
    let vivid = curve_soft_part(vec3f(length(vec2f(blue, red)) * 2.4)).x;
    let fade = max((vivid - 0.7) * 0.8, 0.0);
    let kept = color * (curve_soft_part(vec3f(bright)).x / max(bright, 0.00001));
    let washed = curve_soft_part(mix(color, vec3f(bright), fade * fade));
    return mix(max(kept, vec3f(0.0)), washed, vivid * vivid) * 0.97;
}

fn curve_own_part(value: vec3f) -> vec3f {
    let raised = pow(value, vec3f(1.15));
    return raised / (raised + 0.634);
}

fn curve_own(color: vec3f) -> vec3f {
    let peak = max(max(color.r, color.g), color.b);
    let mapped = curve_own_part(vec3f(peak)).x;
    let hue = color * (mapped / max(peak, 0.000001));
    let faded = mix(hue, vec3f(mapped), pow(mapped, 7.0));
    return mix(faded, curve_own_part(color), 0.45);
}
