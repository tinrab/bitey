#import bitey::screen
#import bitey::effect

struct FocusRow {
    distance: f32,
    scale: f32,
    most: f32,
    share: f32,
    shape: u32,
    tiles: i32,
    spare_a: u32,
    spare_b: u32,
}

@group(0) @binding(1) var<uniform> focus: FocusRow;
@group(0) @binding(2) var focus_depth: texture_depth_2d;
@group(0) @binding(3) var focus_first: texture_2d<f32>;
@group(0) @binding(4) var focus_second: texture_2d<f32>;
@group(0) @binding(5) var focus_sampler: sampler;

const FOCUS_TILE: i32 = 8;
const FOCUS_LEAST_TAPS: f32 = 24.0;
const FOCUS_MOST_TAPS: f32 = 160.0;
const FOCUS_SOFT: u32 = 0u;
const FOCUS_HEXAGON: u32 = 2u;

fn focus_circle(pixel: vec2i) -> f32 {
    let depth = textureLoad(focus_depth, effect_source(pixel, textureDimensions(focus_depth)), 0);
    let lens = effect.view_to_clip;
    var circle = focus.scale;
    if (effect.flags & EFFECT_ORTHOGRAPHIC) != 0u {
        let away = max((lens[3].z - depth) / lens[2].z, 0.0001);
        circle *= 1.0 - focus.distance / away;
    } else {
        circle *= 1.0 - focus.distance * depth / effect.near;
    }
    return clamp(circle, -focus.most, focus.most);
}

@fragment
fn focus_half(in: ScreenOut) -> @location(0) vec4f {
    let last = vec2i(textureDimensions(focus_first)) - 1;
    let corner = vec2i(in.position.xy) * 2;
    var colors: array<vec3f, 4>;
    var circles: array<f32, 4>;
    var least = focus.most;
    for (var i = 0; i < 4; i += 1) {
        let at = min(corner + vec2i(i & 1, i >> 1u), last);
        colors[i] = effect_finite(textureLoad(focus_first, at, 0).rgb);
        circles[i] = focus_circle(at);
        least = min(least, circles[i]);
    }
    var sum = vec3f(0.0);
    var total = 0.0;
    for (var i = 0; i < 4; i += 1) {
        let weight = 1.0 / (1.0 + abs(circles[i] - least));
        sum += colors[i] * weight;
        total += weight;
    }
    return vec4f(sum / total, least * 0.5);
}

@fragment
fn focus_tile(in: ScreenOut) -> @location(0) vec4f {
    let last = vec2i(textureDimensions(focus_first)) - 1;
    let corner = vec2i(in.position.xy) * FOCUS_TILE;
    var near = 0.0;
    for (var y = 0; y < FOCUS_TILE; y += 1) {
        for (var x = 0; x < FOCUS_TILE; x += 1) {
            near = max(near, -textureLoad(focus_first, min(corner + vec2i(x, y), last), 0).a);
        }
    }
    return vec4f(near, 0.0, 0.0, 0.0);
}

@fragment
fn focus_wide(in: ScreenOut) -> @location(0) vec4f {
    let last = vec2i(textureDimensions(focus_first)) - 1;
    let here = vec2i(in.position.xy);
    var near = 0.0;
    for (var y = -focus.tiles; y <= focus.tiles; y += 1) {
        for (var x = -focus.tiles; x <= focus.tiles; x += 1) {
            let at = here + vec2i(x, y);
            if any(at < vec2i(0)) || any(at > last) {
                continue;
            }
            let circle = textureLoad(focus_first, at, 0).r;
            let gap = vec2f(max(abs(vec2i(x, y)) - 1, vec2i(0)) * FOCUS_TILE);
            if length(gap) <= circle {
                near = max(near, circle);
            }
        }
    }
    return vec4f(near, 0.0, 0.0, 0.0);
}

fn focus_taps(circle: f32) -> f32 {
    return floor(clamp(circle * circle * 1.5, FOCUS_LEAST_TAPS, FOCUS_MOST_TAPS));
}

fn focus_spot(index: f32, turn: f32, taps: f32) -> vec2f {
    let radius = sqrt((index + 0.5) / taps);
    let angle = index * 2.39996323 + turn;
    return vec2f(cos(angle), sin(angle)) * radius;
}

fn focus_length(spot: vec2f) -> f32 {
    if focus.shape == FOCUS_HEXAGON {
        let a = abs(spot);
        return max(a.x * 0.8660254 + a.y * 0.5, a.y) / 0.8660254;
    }
    return length(spot);
}

fn focus_weight(away: f32, circle: f32) -> f32 {
    let inside = saturate(circle - away + 0.75);
    if focus.shape == FOCUS_SOFT {
        let part = away / max(circle, 0.5);
        return inside * exp(-2.5 * part * part);
    }
    return inside;
}

struct FocusOut {
    @location(0) far: vec4f,
    @location(1) near: vec4f,
}

fn focus_at(place: vec2f) -> vec4f {
    let last = vec2i(textureDimensions(focus_first)) - 1;
    return textureLoad(focus_first, clamp(vec2i(floor(place)), vec2i(0), last), 0);
}

fn focus_reach(pixel: vec2f) -> f32 {
    let tiles = vec2f(textureDimensions(focus_second)) * f32(FOCUS_TILE);
    return textureSampleLevel(focus_second, focus_sampler, pixel / tiles, 0.0).r;
}

@fragment
fn focus_gather(in: ScreenOut) -> FocusOut {
    let here = textureLoad(focus_first, vec2i(in.position.xy), 0);
    let turn = pixel_noise(in.position.xy) * 6.2831853;
    var out: FocusOut;
    out.far = vec4f(0.0);
    out.near = vec4f(0.0);
    if here.a > 0.25 {
        let taps = focus_taps(here.a);
        var total = min(1.0, taps / (3.14159265 * here.a * here.a));
        var sum = here.rgb * total;
        for (var i = 0.0; i < taps; i += 1.0) {
            let spot = focus_spot(i, turn, taps) * here.a;
            let there = focus_at(in.position.xy + spot);
            let weight = focus_weight(focus_length(spot), min(there.a, here.a));
            sum += there.rgb * weight;
            total += weight;
        }
        out.far = vec4f(sum / total, 1.0);
    }
    let reach = focus_reach(in.position.xy);
    if reach > 0.25 {
        let taps = focus_taps(reach);
        var sum = vec3f(0.0);
        var total = 0.0;
        var behind = here.rgb * 0.0001;
        var others = 0.0001;
        for (var i = 0.0; i < taps; i += 1.0) {
            let spot = focus_spot(i, turn, taps) * reach;
            let there = focus_at(in.position.xy + spot);
            let circle = -there.a;
            let apart = 1.0 - smoothstep(0.25, 0.5, circle / max(-here.a, 0.5));
            behind += there.rgb * apart;
            others += apart;
            if circle <= 0.25 {
                continue;
            }
            let weight = focus_weight(focus_length(spot), circle) / max(circle * circle, 1.0);
            sum += there.rgb * weight;
            total += weight;
        }
        if total > 0.0 {
            let cover = saturate(total * reach * reach / (taps * focus.share)) * smoothstep(0.25, 1.0, reach);
            let inside = smoothstep(0.5, 1.5, -here.a);
            let filled = (1.0 - cover) * inside;
            out.near = vec4f(sum / total * cover + behind / others * filled, cover + filled);
        }
    }
    return out;
}

@fragment
fn focus_fill_far(in: ScreenOut) -> @location(0) vec4f {
    let pixel = vec2i(in.position.xy);
    let last = vec2i(textureDimensions(focus_first)) - 1;
    let spread = clamp(textureLoad(focus_second, pixel, 0).a * 0.12, 0.0, 3.0);
    var sum = textureLoad(focus_first, pixel, 0);
    if sum.a <= 0.0 {
        return sum;
    }
    for (var y = -1; y <= 1; y += 1) {
        for (var x = -1; x <= 1; x += 1) {
            let at = pixel + vec2i(round(vec2f(vec2i(x, y)) * spread));
            if any(at != pixel) {
                sum += textureLoad(focus_first, clamp(at, vec2i(0), last), 0);
            }
        }
    }
    return vec4f(sum.rgb / sum.a, 1.0);
}

@fragment
fn focus_fill_near(in: ScreenOut) -> @location(0) vec4f {
    let pixel = vec2i(in.position.xy);
    let last = vec2i(textureDimensions(focus_first)) - 1;
    let spread = clamp(focus_reach(in.position.xy) * 0.12, 0.0, 3.0);
    var sum = vec4f(0.0);
    for (var y = -1; y <= 1; y += 1) {
        for (var x = -1; x <= 1; x += 1) {
            let at = pixel + vec2i(round(vec2f(vec2i(x, y)) * spread));
            sum += textureLoad(focus_first, clamp(at, vec2i(0), last), 0);
        }
    }
    return sum / 9.0;
}

@fragment
fn focus_join(in: ScreenOut) -> @location(0) vec4f {
    let circle = focus_circle(vec2i(in.position.xy));
    let step = effect.texel;
    var far = vec4f(0.0);
    var near = vec4f(0.0);
    for (var i = 0; i < 4; i += 1) {
        let uv = in.uv + (vec2f(vec2i(i & 1, i >> 1u)) * 2.0 - 1.0) * step;
        far += textureSampleLevel(focus_first, focus_sampler, uv, 0.0);
        near += textureSampleLevel(focus_second, focus_sampler, uv, 0.0) * 0.25;
    }
    let behind = far.rgb / max(far.a, 0.0001);
    let share = smoothstep(0.5, 2.0, circle) * saturate(far.a);
    let inside = smoothstep(1.0, 3.0, -circle) * smoothstep(0.0, 0.25, near.a);
    near = mix(near, near / max(near.a, 0.0001), inside);
    let kept = 1.0 - near.a;
    return vec4f(behind * share * kept + near.rgb, 1.0 - (1.0 - share) * kept);
}
