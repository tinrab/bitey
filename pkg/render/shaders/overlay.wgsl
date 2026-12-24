#import bitey::core
#import bitey::gradient
#import bitey::letter
#import bitey::even_colors

struct OverlayFrame {
    size: vec2f,
    encode: u32,
    clips: u32,
    looks: u32,
    outlines: u32,
    looks_at: u32,
    clips_at: u32,
}

struct OverlayQuad {
    x: f32,
    y: f32,
    width: f32,
    height: f32,
    u0: f32,
    v0: f32,
    u1: f32,
    v1: f32,
    color: u32,
    look: u32,
    kind: u32,
    clip: u32,
    image: u32,
    place: u32,
    paint: u32,
    row: u32,
}

struct OverlayLook {
    radii: vec4f,
    widths: vec4f,
    fill: u32,
    border: u32,
    style: u32,
    shadows: u32,
    gradient: u32,
    border_gradient: u32,
    blur: f32,
    blurs: u32,
    downs: vec4f,
}

struct OverlayClip {
    low: vec2f,
    high: vec2f,
    place: u32,
    up: u32,
    radii: vec4f,
    downs: vec4f,
}

@group(3) @binding(0) var<uniform> overlay: OverlayFrame;
@group(3) @binding(1) var<storage, read> overlay_quads: array<OverlayQuad>;
@group(3) @binding(2) var overlay_glyphs: texture_2d<f32>;
@group(3) @binding(3) var overlay_sampler: sampler;
@group(3) @binding(4) var<storage, read> overlay_words: array<u32>;
@group(3) @binding(6) var overlay_layer: texture_2d<f32>;
@group(3) @binding(7) var overlay_back: texture_2d<f32>;

fn overlay_four(at: u32) -> vec4f {
    return bitcast<vec4f>(vec4u(overlay_words[at], overlay_words[at + 1u], overlay_words[at + 2u], overlay_words[at + 3u]));
}

fn overlay_look(index: u32) -> OverlayLook {
    let at = overlay.looks_at + index * 20u;
    var out: OverlayLook;
    out.radii = overlay_four(at);
    out.widths = overlay_four(at + 4u);
    out.fill = overlay_words[at + 8u];
    out.border = overlay_words[at + 9u];
    out.style = overlay_words[at + 10u];
    out.shadows = overlay_words[at + 11u];
    out.gradient = overlay_words[at + 12u];
    out.border_gradient = overlay_words[at + 13u];
    out.blur = bitcast<f32>(overlay_words[at + 14u]);
    out.blurs = overlay_words[at + 15u];
    out.downs = overlay_four(at + 16u);
    return out;
}

fn overlay_clip(index: u32) -> OverlayClip {
    let at = overlay.clips_at + index * 16u;
    let edges = overlay_four(at);
    var out: OverlayClip;
    out.low = edges.xy;
    out.high = edges.zw;
    out.place = overlay_words[at + 4u];
    out.up = overlay_words[at + 5u];
    out.radii = overlay_four(at + 8u);
    out.downs = overlay_four(at + 12u);
    return out;
}

const OVERLAY_IMAGE: u32 = 1u;
const OVERLAY_GLYPH: u32 = 2u;
const OVERLAY_PAINT: u32 = 3u;
const OVERLAY_FIELD: u32 = 4u;
const OVERLAY_LAYER: u32 = 5u;
const OVERLAY_LINE: u32 = 6u;
const OVERLAY_AREA: u32 = 7u;
const OVERLAY_HUES: u32 = 8u;
const OVERLAY_COLOR_GLYPH: u32 = 9u;
const OVERLAY_CRISP: u32 = 10u;

const BORDER_DASHED: u32 = 1u;
const BORDER_DOTTED: u32 = 2u;
const BORDER_DOUBLE: u32 = 3u;
const BORDER_GROOVE: u32 = 4u;
const BORDER_RIDGE: u32 = 5u;
const BORDER_INSET: u32 = 6u;
const BORDER_OUTSET: u32 = 7u;

struct OverlayVertex {
    @builtin(position) position: vec4f,
    @location(0) local: vec2f,
    @location(1) uv: vec2f,
    @location(2) @interpolate(flat) half_size: vec2f,
    @location(3) @interpolate(flat) fill: vec4f,
    @location(4) @interpolate(flat) radii: vec4f,
    @location(5) @interpolate(flat) uv_range: vec4f,
    @location(6) @interpolate(flat) tint: vec4f,
    @location(7) @interpolate(flat) kind: vec4u,
    @location(8) @interpolate(flat) links: vec4u,
    @location(9) @interpolate(flat) downs: vec4f,
}

struct OverlayShadow {
    color: vec4f,
    shift: vec2f,
    size: f32,
    spread: f32,
    inner: bool,
}

fn overlay_color(packed: u32) -> vec4f {
    let c = unpack4x8unorm(packed);
    if overlay.encode != 0u {
        return c;
    }
    return vec4f(to_linear(c.rgb), c.a);
}

fn overlay_axis(at: u32) -> vec2f {
    return vec2f(bitcast<f32>(overlay_words[at]), bitcast<f32>(overlay_words[at + 1u]));
}

fn overlay_carry(at: u32, p: vec2f) -> vec2f {
    return overlay_axis(at) * p.x + overlay_axis(at + 2u) * p.y + overlay_axis(at + 4u);
}

fn overlay_shadow_at(at: u32) -> OverlayShadow {
    var out: OverlayShadow;
    out.color = overlay_color(overlay_words[at]);
    out.size = bitcast<f32>(overlay_words[at + 1u]);
    out.shift = overlay_axis(at + 2u);
    out.spread = bitcast<f32>(overlay_words[at + 4u]);
    out.inner = overlay_words[at + 5u] != 0u;
    return out;
}

struct OverlayRadii {
    across: vec4f,
    down: vec4f,
}

fn overlay_fit(radii: vec4f, downs: vec4f, size: vec2f) -> OverlayRadii {
    let r = select(radii, vec4f(size.x * 0.5), radii < vec4f(0.0));
    let d = select(downs, vec4f(size.y * 0.5), downs < vec4f(0.0));
    let across = max(max(r.x + r.y, r.z + r.w), 0.0001);
    let down = max(max(d.x + d.w, d.y + d.z), 0.0001);
    let share = min(1.0, min(size.x / across, size.y / down));
    return OverlayRadii(r * share, d * share);
}

@vertex
fn overlay_vertex(@builtin(vertex_index) vertex: u32, @builtin(instance_index) instance: u32) -> OverlayVertex {
    let quad = overlay_quads[instance];
    let corner = vec2f(f32((0x32u >> vertex) & 1u), f32((0x2Cu >> vertex) & 1u));
    let size = vec2f(quad.width, quad.height);
    let origin = vec2f(quad.x, quad.y);
    let center = origin + size * 0.5;

    var out: OverlayVertex;
    out.half_size = size * 0.5;
    out.tint = overlay_color(quad.color);
    out.fill = out.tint;
    out.radii = vec4f(0.0);
    out.downs = vec4f(0.0);
    let sharp = quad.kind == OVERLAY_IMAGE && texture_is_crisp(quad.image);
    out.kind = vec4u(select(quad.kind, OVERLAY_CRISP, sharp), quad.image, 0u, 0u);
    out.links = vec4u(quad.place, quad.row, quad.paint, 0u);

    var low = origin;
    var high = origin + size;
    if quad.kind != OVERLAY_GLYPH && quad.kind != OVERLAY_FIELD && quad.kind != OVERLAY_LAYER && quad.kind != OVERLAY_COLOR_GLYPH {
        var grow = 1.0;
        if quad.place != 0u {
            let across = overlay_axis(quad.place);
            let down = overlay_axis(quad.place + 2u);
            grow = clamp(1.5 / max(min(length(across), length(down)), 0.01), 1.0, 64.0);
        }
        if quad.look != 0u && quad.look < overlay.looks {
            let look = overlay_look(quad.look);
            out.kind.z = quad.look;
            if quad.kind != OVERLAY_IMAGE && quad.kind != OVERLAY_HUES && quad.kind != OVERLAY_CRISP {
                out.fill *= overlay_color(look.fill);
            }
            let fitted = overlay_fit(look.radii, look.downs, size);
            out.radii = fitted.across;
            out.downs = fitted.down;
            if look.shadows != 0u {
                let count = min(overlay_words[look.shadows], 8u);
                for (var i = 0u; i < count; i += 1u) {
                    let shadow = overlay_shadow_at(look.shadows + 1u + i * 6u);
                    if !shadow.inner {
                        let reach = vec2f(max(shadow.size, 0.0) + shadow.spread + 1.0);
                        low = min(low, origin + shadow.shift - reach);
                        high = max(high, origin + size + shadow.shift + reach);
                    }
                }
            }
        }
        low = min(low, origin - grow);
        high = max(high, origin + size + grow);
    } else if quad.kind == OVERLAY_GLYPH && quad.look < overlay.looks {
        out.kind.z = quad.look;
    }

    if quad.clip < overlay.clips {
        let clip = overlay_clip(quad.clip);
        low = clamp(low, clip.low, max(clip.low, clip.high));
        high = clamp(high, clip.low, max(clip.low, clip.high));
        out.kind.w = select(clip.up, quad.clip, any(clip.radii > vec4f(0.0)));
    }
    let at = mix(low, high, corner);
    out.local = at - center;
    let share = (at - origin) / max(size, vec2f(0.0001));
    out.uv = mix(vec2f(quad.u0, quad.v0), vec2f(quad.u1, quad.v1), share);
    if quad.kind == OVERLAY_LINE || quad.kind == OVERLAY_AREA {
        out.uv_range = vec4f(quad.u0, quad.v0, quad.u1, quad.v1) - vec4f(center, center);
    } else {
        out.uv_range = vec4f(min(quad.u0, quad.u1), min(quad.v0, quad.v1), max(quad.u0, quad.u1), max(quad.v0, quad.v1));
    }
    var placed = at;
    if quad.place != 0u {
        placed = overlay_carry(quad.place, at);
    }
    let screen = placed / overlay.size * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0);
    out.position = vec4f(screen, 0.0, 1.0);
    if quad.width <= 0.0 || quad.height <= 0.0 {
        out.position = vec4f(-2.0, -2.0, 0.0, 1.0);
    }
    return out;
}

fn overlay_side(p: vec2f, half_size: vec2f, radii: vec4f, downs: vec4f) -> vec2f {
    let low = half_size + p;
    let high = half_size - p;
    if low.x < radii.x && low.y < downs.x {
        return vec2f(-1.0, -1.0);
    }
    if high.x < radii.y && low.y < downs.y {
        return vec2f(1.0, -1.0);
    }
    if high.x < radii.z && high.y < downs.z {
        return vec2f(1.0, 1.0);
    }
    if low.x < radii.w && high.y < downs.w {
        return vec2f(-1.0, 1.0);
    }
    return select(vec2f(-1.0), vec2f(1.0), p > vec2f(0.0));
}

fn overlay_corner(side: vec2f, radii: vec4f) -> f32 {
    return select(select(radii.x, radii.w, side.y > 0.0), select(radii.y, radii.z, side.y > 0.0), side.x > 0.0);
}

fn overlay_distance(p: vec2f, half_size: vec2f, radii: vec4f, downs: vec4f) -> f32 {
    let side = overlay_side(p, half_size, radii, downs);
    var radius = overlay_corner(side, radii);
    let deep = overlay_corner(side, downs);
    if radius <= 0.0 || deep <= 0.0 {
        radius = 0.0;
    } else if abs(radius - deep) > 0.001 {
        let reach = vec2f(radius, deep);
        let q = p * side - half_size + reach;
        if q.x <= 0.0 || q.y <= 0.0 {
            let edge = abs(p) - half_size;
            return max(edge.x, edge.y);
        }
        let k0 = length(q / reach);
        let k1 = length(q / (reach * reach));
        return k0 * (k0 - 1.0) / max(k1, 0.0001);
    }
    let q = p * side - half_size + radius;
    return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

fn overlay_inner(p: vec2f, half_size: vec2f, radii: vec4f, downs: vec4f, widths: vec4f) -> f32 {
    let side = overlay_side(p, half_size, radii, downs);
    let right = side.x > 0.0;
    let bottom = side.y > 0.0;
    let radius = vec2f(overlay_corner(side, radii), overlay_corner(side, downs));
    let wide = vec2f(select(widths.x, widths.z, right), select(widths.y, widths.w, bottom));
    let open = select(vec2f(0.0), vec2f(1.0), wide <= vec2f(0.0));
    let reach = max(radius - wide, vec2f(0.0));
    let past = p * side - half_size + wide - open;
    let other = vec2f(select(p.x - half_size.x + widths.z, widths.x - half_size.x - p.x, right), select(p.y - half_size.y + widths.w, widths.y - half_size.y - p.y, bottom));
    let flat_side = max(max(past.x, past.y), max(other.x, other.y));
    let q = past + open + reach;
    if reach.x <= 0.0 || reach.y <= 0.0 {
        return flat_side;
    }
    if q.x <= 0.0 || q.y <= 0.0 {
        return flat_side;
    }
    let k0 = length(q / reach);
    let k1 = length(q / (reach * reach));
    return k0 * (k0 - 1.0) / max(k1, 0.0001);
}

fn overlay_along(p: vec2f, half_size: vec2f, radii: vec4f) -> vec2f {
    let quarter = radii * 1.57079633;
    let top = 2.0 * half_size.x - radii.x - radii.y;
    let right = 2.0 * half_size.y - radii.y - radii.z;
    let bottom = 2.0 * half_size.x - radii.z - radii.w;
    let left = 2.0 * half_size.y - radii.w - radii.x;
    let to_right = top + quarter.y;
    let to_bottom = to_right + right + quarter.z;
    let to_left = to_bottom + bottom + quarter.w;
    let whole = to_left + left + quarter.x;
    let side = overlay_side(p, half_size, radii, radii);
    let east = side.x > 0.0;
    let south = side.y > 0.0;
    let radius = overlay_corner(side, radii);
    let q = p * side - half_size + radius;
    if q.x > 0.0 && q.y > 0.0 && radius > 0.0 {
        if east && !south {
            return vec2f(top + radius * atan2(q.x, q.y), whole);
        }
        if east {
            return vec2f(to_right + right + radius * atan2(q.y, q.x), whole);
        }
        if south {
            return vec2f(to_bottom + bottom + radius * atan2(q.x, q.y), whole);
        }
        return vec2f(to_left + left + radius * atan2(q.y, q.x), whole);
    }
    if q.y > q.x {
        if south {
            return vec2f(to_bottom + half_size.x - radii.z - p.x, whole);
        }
        return vec2f(p.x + half_size.x - radii.x, whole);
    }
    if east {
        return vec2f(to_right + p.y + half_size.y - radii.y, whole);
    }
    return vec2f(to_left + half_size.y - radii.w - p.y, whole);
}

fn overlay_border(p: vec2f, half_size: vec2f, radii: vec4f, look: OverlayLook, color: vec4f, distance: f32, inner: f32, pixel: f32) -> vec4f {
    if look.style == 0u {
        return color;
    }
    let depth = -distance / max(inner - distance, 0.0001);
    if look.style == BORDER_DOUBLE {
        let wide = inner - distance;
        let gap = abs(depth - 0.5) * wide - wide / 6.0;
        return color * clamp(0.5 + gap / pixel, 0.0, 1.0);
    }
    if look.style >= BORDER_GROOVE {
        let near = min(half_size.x + p.x, half_size.y + p.y);
        let far = min(half_size.x - p.x, half_size.y - p.y);
        var light = near < far;
        if look.style == BORDER_GROOVE || look.style == BORDER_INSET {
            light = !light;
        }
        if (look.style == BORDER_GROOVE || look.style == BORDER_RIDGE) && depth > 0.5 {
            light = !light;
        }
        let shade = select(color.rgb * 0.35, mix(color.rgb, vec3f(color.a), 0.35), light);
        return vec4f(shade, color.a);
    }
    let wide = max(max(look.widths.x, look.widths.y), max(look.widths.z, look.widths.w));
    let along = overlay_along(p, half_size - wide * 0.5, max(radii - wide * 0.5, vec4f(0.0)));
    let dotted = look.style == BORDER_DOTTED;
    let pitch = select(5.0, 2.0, dotted) * wide;
    let step = along.y / max(round(along.y / pitch), 1.0);
    let off = abs(fract(along.x / step) - 0.5) * step;
    if dotted && wide >= 2.0 {
        let away = length(vec2f(off, distance + wide * 0.5));
        return color * clamp(0.5 - (away - wide * 0.5) / pixel, 0.0, 1.0);
    }
    let half_dash = step * select(0.3, 0.25, dotted);
    return color * clamp(0.5 - (off - half_dash) / pixel, 0.0, 1.0);
}

fn overlay_erf(x: vec4f) -> vec4f {
    let a = abs(x);
    let t = 1.0 + a * (0.278393 + a * (0.230389 + a * a * 0.078108));
    let u = t * t;
    return sign(x) * (1.0 - 1.0 / (u * u));
}

fn overlay_shadow(p: vec2f, half_size: vec2f, radii: vec4f, downs: vec4f, size: f32) -> f32 {
    if half_size.x <= 0.0 || half_size.y <= 0.0 {
        return 0.0;
    }
    if size < 0.5 {
        return clamp(0.5 - overlay_distance(p, half_size, radii, downs), 0.0, 1.0);
    }
    let sigma = size * 0.45;
    let reach = 2.2 * sigma;
    let from_y = clamp(p.y - reach, -half_size.y, half_size.y);
    let to_y = clamp(p.y + reach, -half_size.y, half_size.y);
    let step = (to_y - from_y) * 0.125;
    let scale = 0.70710678 / sigma;
    var sum = 0.0;
    for (var i = 0; i < 8; i++) {
        let y = from_y + step * (f32(i) + 0.5);
        let above = max(vec2f(-y - half_size.y) + downs.xy, vec2f(0.0)) / max(downs.xy, vec2f(0.0001));
        let below = max(vec2f(y - half_size.y) + downs.wz, vec2f(0.0)) / max(downs.wz, vec2f(0.0001));
        let wide = vec2f(half_size.x) - radii.xy * (1.0 - sqrt(max(1.0 - above * above, vec2f(0.0)))) - radii.wz * (1.0 - sqrt(max(1.0 - below * below, vec2f(0.0))));
        let across = overlay_erf(vec4f(p.x + wide.x, p.x - wide.y, 0.0, 0.0) * scale);
        let away = p.y - y;
        sum += (across.x - across.y) * 0.5 * exp(-away * away / (2.0 * sigma * sigma)) * step;
    }
    return clamp(sum / (sigma * 2.5066283), 0.0, 1.0);
}

fn overlay_over(front: vec4f, back: vec4f) -> vec4f {
    return front + back * (1.0 - front.a);
}

fn overlay_inside(start: u32, pixel: vec2f) -> f32 {
    var cover = 1.0;
    var at = start;
    for (var i = 0; i < 16 && at != 0u; i += 1) {
        let clip = overlay_clip(at);
        var p = pixel;
        if clip.place != 0u {
            p = overlay_carry(clip.place + 6u, pixel);
        }
        let half_size = max(clip.high - clip.low, vec2f(0.0)) * 0.5;
        let fitted = overlay_fit(clip.radii, clip.downs, half_size * 2.0);
        cover *= clamp(0.5 - overlay_distance(p - clip.low - half_size, half_size, fitted.across, fitted.down), 0.0, 1.0);
        at = clip.up;
    }
    return cover;
}

fn overlay_encoded(c: vec4f) -> vec4f {
    if overlay.encode == 0u {
        return c;
    }
    let alpha = max(c.a, 0.0001);
    return vec4f(to_srgb(c.rgb / alpha) * c.a, c.a);
}

fn overlay_decoded(c: vec4f) -> vec4f {
    if overlay.encode == 0u {
        return c;
    }
    return vec4f(to_linear(c.rgb), c.a);
}

#if PAINT
struct PaintIn {
    uv: vec2f,
    at: vec2f,
    size: vec2f,
    pixel: vec2f,
    color: vec4f,
    fill: vec4f,
    border: vec4f,
    border_width: f32,
    radius: f32,
    edge: f32,
    time: f32,
}

fn paint_image(slot: u32, uv: vec2f) -> vec4f {
    return texture_color_inside(slot, uv);
}
#endif

fn overlay_cubic(uv: vec2f, level: u32) -> vec4f {
    let size = vec2f(textureDimensions(overlay_back, level));
    let at = uv * size - 0.5;
    let base = floor(at);
    let f = at - base;
    let w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
    let w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
    let w2 = (1.0 + 3.0 * f + 3.0 * f * f - 3.0 * f * f * f) / 6.0;
    let w3 = f * f * f / 6.0;
    let near = (base - 0.5 + w1 / (w0 + w1)) / size;
    let far = (base + 1.5 + w3 / (w2 + w3)) / size;
    let a = w0 + w1;
    let b = w2 + w3;
    let l = f32(level);
    return textureSampleLevel(overlay_back, overlay_sampler, vec2f(near.x, near.y), l) * a.x * a.y
        + textureSampleLevel(overlay_back, overlay_sampler, vec2f(far.x, near.y), l) * b.x * a.y
        + textureSampleLevel(overlay_back, overlay_sampler, vec2f(near.x, far.y), l) * a.x * b.y
        + textureSampleLevel(overlay_back, overlay_sampler, vec2f(far.x, far.y), l) * b.x * b.y;
}

fn overlay_behind(pixel: vec2f, blur: f32, shape: u32) -> vec4f {
    if shape != 0u {
        return overlay_spread(pixel, max(blur, 1.0), shape == 2u);
    }
    let last = textureNumLevels(overlay_back) - 1u;
    let level = clamp(log2(max(blur, 1.0)), 0.0, f32(last));
    let low = u32(floor(level));
    let uv = pixel / vec2f(textureDimensions(overlay_back, 0));
    return mix(overlay_cubic(uv, low), overlay_cubic(uv, min(low + 1u, last)), level - floor(level));
}

fn overlay_spread(pixel: vec2f, reach: f32, discs: bool) -> vec4f {
    let size = vec2f(textureDimensions(overlay_back, 0));
    let count = select(36u, 61u, discs);
    let level = max(log2(reach * select(2.0 / 6.0, 1.7725 / 7.81, discs)), 0.0);
    var sum = vec3f(0.0);
    var weight = 0.0;
    for (var i = 0u; i < count; i++) {
        var by = (vec2f(f32(i % 6u), f32(i / 6u)) - 2.5) / 3.0;
        if discs {
            let angle = f32(i) * 2.39996323;
            by = vec2f(cos(angle), sin(angle)) * sqrt((f32(i) + 0.5) / f32(count));
        }
        let color = textureSampleLevel(overlay_back, overlay_sampler, (pixel + by * reach) / size, level).rgb;
        let bright = dot(color, vec3f(0.2126, 0.7152, 0.0722));
        let own = select(1.0, 1.0 + 12.0 * bright * bright * bright, discs);
        sum += color * own;
        weight += own;
    }
    return vec4f(sum / weight, 1.0);
}

fn overlay_way(packed: u32) -> vec2f {
    let angle = f32(packed & 0xFFFFu) / 65535.0 * 6.28318531;
    return vec2f(cos(angle), sin(angle));
}

fn overlay_line(p: vec2f, ends: vec4f, half_width: f32, cuts: u32, flags: u32, pixel: f32) -> f32 {
    let from_start = p - ends.xy;
    let from_end = p - ends.zw;
    if (flags & 1u) != 0u && dot(from_start, overlay_way(cuts)) < 0.0 {
        return 0.0;
    }
    if (flags & 2u) != 0u && dot(from_end, overlay_way(cuts >> 16u)) >= 0.0 {
        return 0.0;
    }
    let way = ends.zw - ends.xy;
    let t = clamp(dot(from_start, way) / max(dot(way, way), 0.000001), 0.0, 1.0);
    let away = length(from_start - way * t);
    let least = max(half_width, 0.5 * pixel);
    return clamp(0.5 + (least - away) / pixel, 0.0, 1.0) * min(half_width / least, 1.0);
}

fn overlay_area(p: vec2f, ends: vec4f, base: f32, pixel: f32) -> f32 {
    if p.x < ends.x || p.x >= ends.z {
        return 0.0;
    }
    let slope = (ends.w - ends.y) / max(ends.z - ends.x, 0.0001);
    let away = (p.y - ends.y - slope * (p.x - ends.x)) / sqrt(1.0 + slope * slope);
    let below = p.y - base;
    let cover = clamp(0.5 + away / pixel, 0.0, 1.0) - clamp(0.5 + below / pixel, 0.0, 1.0);
    return abs(cover);
}

fn overlay_hue(h: f32) -> vec3f {
    return clamp(abs(fract(vec3f(h) + vec3f(0.0, 0.66666667, 0.33333333)) * 6.0 - 3.0) - 1.0, vec3f(0.0), vec3f(1.0));
}

fn overlay_hsl(hue: f32, strength: f32, light: f32) -> vec3f {
    return light + (overlay_hue(hue) - 0.5) * strength * (1.0 - abs(2.0 * light - 1.0));
}

fn overlay_hues(uv: vec2f, mode: u32, hue: f32, size: vec2f) -> vec4f {
    if mode == 1u {
        return vec4f(overlay_hue(select(uv.x, uv.y, size.y > size.x)), 1.0);
    }
    if mode == 2u {
        let p = uv * 2.0 - 1.0;
        let turn = fract(atan2(p.y, p.x) / 6.28318531 + 1.0);
        return vec4f(mix(vec3f(1.0), overlay_hue(turn), clamp(length(p), 0.0, 1.0)) * hue, 1.0);
    }
    if mode == 3u {
        let cell = floor(uv * size / 6.0);
        let dark = fract((cell.x + cell.y) * 0.5) > 0.25;
        return vec4f(vec3f(select(0.92, 0.72, dark)), 1.0);
    }
    let x = clamp(uv.x, 0.0, 1.0);
    let y = 1.0 - clamp(uv.y, 0.0, 1.0);
    switch mode {
        case 4u: { return vec4f(x, y, hue, 1.0); }
        case 5u: { return vec4f(x, hue, y, 1.0); }
        case 6u: { return vec4f(hue, x, y, 1.0); }
        case 7u: { return vec4f(overlay_hsl(x, y, hue), 1.0); }
        case 8u: { return vec4f(overlay_hsl(x, hue, y), 1.0); }
        case 9u: { return vec4f(to_srgb(even_color(x, y, hue)), 1.0); }
        case 10u: { return vec4f(to_srgb(even_color(x, hue, y)), 1.0); }
        default: {}
    }
    return vec4f(mix(vec3f(1.0), overlay_hue(hue), clamp(uv.x, 0.0, 1.0)) * (1.0 - clamp(uv.y, 0.0, 1.0)), 1.0);
}

@fragment
fn overlay_fragment(in: OverlayVertex) -> @location(0) vec4f {
    let distance = overlay_distance(in.local, in.half_size, in.radii, in.downs);
    let slope = length(vec2f(dpdx(in.local.x), dpdy(in.local.x))) + length(vec2f(dpdx(in.local.y), dpdy(in.local.y)));
    let across = dpdx(in.uv);
    let down = dpdy(in.uv);
    var inside = 1.0;
    if in.kind.w != 0u {
        inside = overlay_inside(in.kind.w, in.position.xy);
    }
    if in.kind.x == OVERLAY_GLYPH || in.kind.x == OVERLAY_FIELD {
        var cover = textureSampleLevel(overlay_glyphs, overlay_sampler, in.uv, 0.0).r;
        if in.kind.x == OVERLAY_FIELD {
            let size = vec2f(textureDimensions(overlay_glyphs, 0));
            cover = letter_cover(cover, letter_footprint(across * size, down * size), 0.0, 0.0);
        }
        if overlay.encode == 0u && in.links.y == 0u {
            cover = letter_ink(cover, in.fill.rgb);
        }
#if !NO_GRADIENTS
        if in.kind.z != 0u && overlay_look(in.kind.z).gradient != 0u {
            return overlay_encoded(gradient_color(overlay_look(in.kind.z).gradient, in.local, in.half_size)) * (in.fill.a * cover * inside);
        }
#endif
        let alpha = in.fill.a * cover * inside;
        return vec4f(in.fill.rgb * alpha, alpha);
    }
    if in.kind.x == OVERLAY_LAYER {
        return textureLoad(overlay_layer, vec2i(in.position.xy), 0) * in.fill.a * inside;
    }
    if in.kind.x == OVERLAY_COLOR_GLYPH {
        let next = vec2f(in.uv_range.z - in.uv_range.x + 2.0 / f32(textureDimensions(overlay_glyphs).x), 0.0);
        let alpha = textureSampleLevel(overlay_glyphs, overlay_sampler, in.uv + next * 3.0, 0.0).r;
        var letter = vec3f(
            textureSampleLevel(overlay_glyphs, overlay_sampler, in.uv, 0.0).r,
            textureSampleLevel(overlay_glyphs, overlay_sampler, in.uv + next, 0.0).r,
            textureSampleLevel(overlay_glyphs, overlay_sampler, in.uv + next * 2.0, 0.0).r,
        ) / max(alpha, 0.0001);
        if overlay.encode == 0u {
            letter = to_linear(min(letter, vec3f(1.0)));
        }
        return vec4f(letter * alpha, alpha) * in.fill.a * inside;
    }
    var pixel = 1.0;
    if in.links.x != 0u {
        pixel = clamp(slope * 0.5, 0.001, 1000.0);
    }
    if in.kind.x == OVERLAY_LINE || in.kind.x == OVERLAY_AREA {
        var cover = 0.0;
        if in.kind.x == OVERLAY_LINE {
            cover = overlay_line(in.local, in.uv_range, bitcast<f32>(in.kind.y), in.links.y, in.links.z, pixel);
        } else {
            cover = overlay_area(in.local, in.uv_range, bitcast<f32>(in.kind.y) + in.uv_range.y, pixel);
        }
        let alpha = in.tint.a * cover * inside;
        return vec4f(in.tint.rgb * alpha, alpha);
    }
    let look = overlay_look(in.kind.z);
    var body = in.fill;
    if in.kind.x == OVERLAY_IMAGE {
        let uv = clamp(in.uv, in.uv_range.xy, in.uv_range.zw);
        var texel = texture_color_part(in.kind.y, uv, in.uv_range, dpdx(in.uv), dpdy(in.uv));
        if overlay.encode != 0u {
            texel = vec4f(to_srgb(texel.rgb), texel.a);
        }
        body *= texel;
    }
#if !NO_GRADIENTS
    if in.kind.x == OVERLAY_HUES {
        let made = overlay_hues(in.uv, in.links.y, bitcast<f32>(in.kind.y), in.half_size * 2.0);
        body = vec4f(select(to_linear(made.rgb), made.rgb, overlay.encode != 0u), made.a * in.tint.a);
    }
#endif
    if in.kind.x == OVERLAY_CRISP {
        let size = texture_size(in.kind.y);
        let spot = in.uv * size;
        let wide = max((abs(across) + abs(down)) * size, vec2f(0.0001));
        let seam = floor(spot + 0.5);
        let snapped = (seam + clamp((spot - seam) / wide, vec2f(-0.5), vec2f(0.5))) / size;
        let half_texel = min(0.5 / size, (in.uv_range.zw - in.uv_range.xy) * 0.5);
        var texel = texture_color_inside_at(in.kind.y, clamp(snapped, in.uv_range.xy + half_texel, in.uv_range.zw - half_texel), 0.0);
        if overlay.encode != 0u {
            texel = vec4f(to_srgb(texel.rgb), texel.a);
        }
        body *= texel;
    }
    var paint = vec4f(body.rgb * body.a, body.a);
#if !NO_GRADIENTS
    if in.kind.z != 0u && look.gradient != 0u {
        let layer = overlay_encoded(gradient_color(look.gradient, in.local, in.half_size));
        paint = overlay_over(vec4f(layer.rgb * in.tint.rgb, layer.a) * in.tint.a, paint);
    }
#endif
#if PAINT
    if in.kind.x == OVERLAY_PAINT {
        var p: PaintIn;
        p.at = in.local + in.half_size;
        p.size = in.half_size * 2.0;
        p.uv = in.uv;
        p.pixel = in.position.xy;
        p.color = overlay_decoded(in.tint);
        p.fill = overlay_decoded(vec4f(paint.rgb / max(paint.a, 0.0001), paint.a));
        p.border = overlay_decoded(overlay_color(look.border));
        p.border_width = look.widths.x;
        p.radius = in.radii.x;
        p.edge = distance;
        p.time = view.time;
        let made = overlay_paint(p, in.links.y);
        paint = overlay_encoded(vec4f(made.rgb * made.a, made.a));
    }
#endif
    let cover = clamp(0.5 - distance / pixel, 0.0, 1.0);
    if in.kind.z == 0u {
        return paint * cover * inside;
    }
    if look.blur > 0.0 && cover > 0.0 {
        paint = overlay_over(paint, vec4f(overlay_behind(in.position.xy, look.blur, look.blurs).rgb, 1.0) * in.tint.a);
    }
    var shadows = 0u;
    if look.shadows != 0u {
        shadows = min(overlay_words[look.shadows], 8u);
    }
    for (var i = shadows; i > 0u; i -= 1u) {
        let shadow = overlay_shadow_at(look.shadows + 1u + (i - 1u) * 6u);
        if shadow.inner && shadow.color.a > 0.0 {
            let hole = in.half_size - shadow.spread;
            let shade = shadow.color.a * (1.0 - overlay_shadow(in.local - shadow.shift, hole, max(in.radii - shadow.spread, vec4f(0.0)), max(in.downs - shadow.spread, vec4f(0.0)), shadow.size));
            paint = overlay_over(vec4f(shadow.color.rgb * shade, shade), paint);
        }
    }
    if look.widths.x + look.widths.y + look.widths.z + look.widths.w > 0.0 {
        let inner = overlay_inner(in.local, in.half_size, in.radii, in.downs, look.widths);
        let ring = clamp(0.5 + inner / pixel, 0.0, 1.0);
        let packed = overlay_color(look.border);
        var border = vec4f(packed.rgb * packed.a, packed.a);
#if !NO_GRADIENTS
        if look.border_gradient != 0u {
            border = overlay_over(overlay_encoded(gradient_color(look.border_gradient, in.local, in.half_size)) * in.tint.a, border);
        }
#endif
        border = overlay_border(in.local, in.half_size, (in.radii + in.downs) * 0.5, look, border, distance, inner, pixel);
        paint = mix(paint, overlay_over(border, paint), ring);
    }
    paint *= cover;
    for (var i = 0u; i < shadows; i += 1u) {
        let shadow = overlay_shadow_at(look.shadows + 1u + i * 6u);
        if !shadow.inner && shadow.color.a > 0.0 {
            let grown = select(in.radii + shadow.spread, vec4f(0.0), in.radii <= vec4f(0.0));
            let deeper = select(in.downs + shadow.spread, vec4f(0.0), in.downs <= vec4f(0.0));
            let shade = shadow.color.a * overlay_shadow(in.local - shadow.shift, in.half_size + shadow.spread, max(grown, vec4f(0.0)), max(deeper, vec4f(0.0)), shadow.size);
            paint = overlay_over(paint, vec4f(shadow.color.rgb * shade, shade) * (1.0 - cover));
        }
    }
    if overlay.outlines != 0u {
        let gap = in.half_size - abs(in.local);
        let near = min(gap.x, gap.y) / pixel;
        let line = saturate(1.5 - abs(near - 0.5)) * step(-0.5, near);
        let tint = overlay_color(select(0xFFFFC800u, 0xFF3C78FFu, in.kind.x == 0u));
        paint = overlay_over(tint * line, paint);
    }
    return paint * inside;
}
