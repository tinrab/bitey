#import bitey::screen
#import bitey::effect

struct TemporalRow {
    last_from_now: mat4x4f,
    jitter: vec2f,
    source_size: vec2f,
    shown_size: vec2f,
    spare: f32,
    fresh: f32,
    longest: f32,
    narrow: f32,
    spare_a: f32,
    spare_b: f32,
}

struct TemporalOut {
    @location(0) shown: vec4f,
    @location(1) kept: vec4f,
}

@group(0) @binding(1) var<uniform> temporal: TemporalRow;
@group(0) @binding(2) var temporal_color: texture_2d<f32>;
@group(0) @binding(3) var temporal_depth: texture_depth_2d;
@group(0) @binding(4) var temporal_motion: texture_2d<f32>;
@group(0) @binding(5) var temporal_history: texture_2d<f32>;
@group(0) @binding(6) var temporal_sampler: sampler;

fn temporal_left() -> f32 {
    return max(effect.exposure * effect.measured / effect_stored(), 0.0000000001);
}

fn temporal_pack(color: vec3f) -> vec3f {
    let c = effect_finite(color) * temporal_left();
    let small = c / (1.0 + max(max(c.r, c.g), c.b));
    return vec3f(dot(small, vec3f(0.25, 0.5, 0.25)), 0.5 * (small.r - small.b), dot(small, vec3f(-0.25, 0.5, -0.25)));
}

fn temporal_unpack(color: vec3f) -> vec3f {
    let base = color.x - color.z;
    let small = clamp(vec3f(base + color.y, color.x + color.z, base - color.y), vec3f(0.0), vec3f(0.99998));
    return small / ((1.0 - max(max(small.r, small.g), small.b)) * temporal_left());
}

fn temporal_past(at: vec2i, uv: vec2f, depth: f32) -> vec2f {
    let moved = textureLoad(temporal_motion, at, 0).xy;
    if depth > 0.0 && all(abs(moved) < vec2f(4.0)) {
        return uv - moved;
    }
    let last = temporal.last_from_now * vec4f(effect_ndc((vec2f(at) + 0.5) / temporal.source_size), max(depth, 0.0000001), 1.0);
    let spot = last.xy / max(last.w, 0.000001);
    let here = (vec2f(at) + 0.5 - temporal.jitter) / temporal.source_size;
    return uv + vec2f(spot.x * 0.5 + 0.5, 0.5 - spot.y * 0.5) - here;
}

fn temporal_recall(uv: vec2f) -> vec3f {
    let size = temporal.shown_size;
    let place = uv * size - 0.5;
    let corner = floor(place);
    let part = place - corner;
    let before = part * (part * (1.0 - 0.5 * part) - 0.5);
    let first = 1.0 + part * part * (1.5 * part - 2.5);
    let after = part * part * (0.5 * part - 0.5);
    let second = 1.0 - before - first - after;
    let middle = first + second;
    let inner = (corner + 0.5 + second / middle) / size;
    let outer = (corner - 0.5) / size;
    let beyond = (corner + 2.5) / size;
    var sum = vec4f(textureSampleLevel(temporal_history, temporal_sampler, inner, 0.0).rgb, 1.0) * (middle.x * middle.y);
    sum += vec4f(textureSampleLevel(temporal_history, temporal_sampler, vec2f(outer.x, inner.y), 0.0).rgb, 1.0) * (before.x * middle.y);
    sum += vec4f(textureSampleLevel(temporal_history, temporal_sampler, vec2f(beyond.x, inner.y), 0.0).rgb, 1.0) * (after.x * middle.y);
    sum += vec4f(textureSampleLevel(temporal_history, temporal_sampler, vec2f(inner.x, outer.y), 0.0).rgb, 1.0) * (middle.x * before.y);
    sum += vec4f(textureSampleLevel(temporal_history, temporal_sampler, vec2f(inner.x, beyond.y), 0.0).rgb, 1.0) * (middle.x * after.y);
    return max(sum.rgb / sum.a, vec3f(0.0));
}

@fragment
fn temporal_fragment(in: ScreenOut) -> TemporalOut {
    let last = vec2i(temporal.source_size) - 1;
    let place = in.uv * temporal.source_size;
    let nearest = clamp(vec2i(floor(place + temporal.jitter)), vec2i(0), last);
    let ratio = temporal.shown_size / temporal.source_size;

    var sum = vec3f(0.0);
    var total = 0.0;
    var mean = vec3f(0.0);
    var square = vec3f(0.0);
    var least = vec3f(10.0);
    var most = vec3f(-10.0);
    var closest = -1.0;
    var closest_at = nearest;
    for (var y = -1; y <= 1; y += 1) {
        for (var x = -1; x <= 1; x += 1) {
            let at = clamp(nearest + vec2i(x, y), vec2i(0), last);
            let color = temporal_pack(textureLoad(temporal_color, at, 0).rgb);
            let away = vec2f(nearest + vec2i(x, y)) + 0.5 - temporal.jitter - place;
            let weight = exp(-dot(away, away) * temporal.narrow);
            sum += color * weight;
            total += weight;
            mean += color;
            square += color * color;
            least = min(least, color);
            most = max(most, color);
            let depth = textureLoad(temporal_depth, at, 0);
            if depth > closest {
                closest = depth;
                closest_at = at;
            }
        }
    }
    let now = sum / max(total, 0.00001);
    mean /= 9.0;
    let spread = sqrt(max(square / 9.0 - mean * mean, vec3f(0.0)));

    let past = temporal_past(closest_at, in.uv, closest);
    let speed = length((past - in.uv) * temporal.shown_size);
    let own = (vec2f(nearest) + 0.5 - temporal.jitter - place) * ratio;
    let trust = clamp(exp(-dot(own, own) * 1.2), 0.02, 1.0);
    let inside = all(past >= vec2f(0.0)) && all(past <= vec2f(1.0)) && temporal.fresh < 0.5;

    var seen = 0.0;
    var mixed = now;
    if inside {
        seen = textureSampleLevel(temporal_history, temporal_sampler, past, 0.0).a;
        let old = temporal_pack(temporal_recall(past) * (effect_stored() / effect_stored_before()));
        let reach = spread * mix(1.5, 1.0, saturate(speed * 0.1)) + 0.0005;
        let low = max(mean - reach, least);
        let high = min(mean + reach, most);
        let middle = (low + high) * 0.5;
        let half = max((high - low) * 0.5, vec3f(0.0002));
        let off = abs((old - middle) / half);
        let over = max(max(off.x, off.y), off.z);
        let held = select(old, middle + (old - middle) / over, over > 1.0);
        let strayed = saturate((over - 1.0) * 0.35) * saturate(length(old - held) * 24.0);
        seen = min(seen * (1.0 - 0.75 * strayed), mix(temporal.longest, temporal.longest * 0.5, saturate(speed * 0.05)));
        mixed = mix(held, now, trust / (seen + trust));
    }
    let color = temporal_unpack(mixed);
    var out: TemporalOut;
    out.shown = vec4f(color, textureLoad(temporal_color, nearest, 0).a);
    out.kept = vec4f(color, seen + trust);
    return out;
}
