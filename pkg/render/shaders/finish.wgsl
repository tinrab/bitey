#import bitey::screen
#import bitey::output

struct FinishRow {
    source: vec2f,
    shown: vec2f,
    sharpen: f32,
    peak: f32,
    art: f32,
    calm: f32,
}

@group(0) @binding(0) var<uniform> finish: FinishRow;
@group(0) @binding(1) var finish_source: texture_2d<f32>;
@group(0) @binding(2) var finish_sampler: sampler;

fn finish_near(at: vec2i) -> vec3f {
    return output_encoded(textureLoad(finish_source, clamp(at, vec2i(0), vec2i(finish.source) - 1), 0).rgb);
}

fn finish_smooth(uv: vec2f) -> vec3f {
    return output_encoded(textureSampleLevel(finish_source, finish_sampler, uv, 0.0).rgb);
}

fn finish_cubic(part: f32) -> vec4f {
    let p = part;
    return vec4f(p * (p * (1.0 - 0.5 * p) - 0.5), 1.0 + p * p * (1.5 * p - 2.5), p * (0.5 + p * (2.0 - 1.5 * p)), p * p * (0.5 * p - 0.5));
}

fn finish_enlarged(uv: vec2f) -> vec3f {
    let place = uv * finish.source - 0.5;
    let corner = vec2i(floor(place));
    let across = finish_cubic(place.x - floor(place.x));
    let along = finish_cubic(place.y - floor(place.y));
    var sum = vec3f(0.0);
    var least = vec3f(65000.0);
    var most = vec3f(0.0);
    for (var y = 0; y < 4; y += 1) {
        for (var x = 0; x < 4; x += 1) {
            let color = finish_near(corner + vec2i(x - 1, y - 1));
            sum += color * (across[x] * along[y]);
            if x > 0 && x < 3 && y > 0 && y < 3 {
                least = min(least, color);
                most = max(most, color);
            }
        }
    }
    return clamp(sum, least, most);
}

fn finish_reduced(uv: vec2f) -> vec3f {
    let ratio = finish.source / finish.shown;
    let taps = vec2i(clamp(ceil(ratio), vec2f(1.0), vec2f(4.0)));
    var sum = vec3f(0.0);
    for (var y = 0; y < taps.y; y += 1) {
        for (var x = 0; x < taps.x; x += 1) {
            let shift = (vec2f(vec2i(x, y)) + 0.5) / vec2f(taps) - 0.5;
            sum += textureSampleLevel(finish_source, finish_sampler, uv + shift / finish.shown, 0.0).rgb;
        }
    }
    return output_encoded(sum / f32(taps.x * taps.y));
}

fn finish_art(uv: vec2f) -> vec3f {
    let edge = floor((finish.shown - finish.source * finish.art) * 0.5);
    let place = (uv * finish.shown - edge) / finish.art - 0.5;
    let near = floor(place);
    let share = saturate((place - near - 0.5) * finish.art + 0.5);
    let corner = vec2i(near);
    let low = mix(finish_plain(corner), finish_plain(corner + vec2i(1, 0)), share.x);
    let high = mix(finish_plain(corner + vec2i(0, 1)), finish_plain(corner + vec2i(1, 1)), share.x);
    return output_encoded(mix(low, high, share.y));
}

fn finish_plain(at: vec2i) -> vec3f {
    return textureLoad(finish_source, clamp(at, vec2i(0), vec2i(finish.source) - 1), 0).rgb;
}

@fragment
fn finish_fragment(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.uv * finish.source);
    let alpha = textureLoad(finish_source, clamp(at, vec2i(0), vec2i(finish.source) - 1), 0).a;
    var color = vec3f(0.0);
    if finish.art > 0.0 {
        color = finish_art(in.uv);
    } else if all(finish.source == finish.shown) {
        color = finish_near(at);
    } else if any(finish.source > finish.shown) {
        color = finish_reduced(in.uv);
    } else {
        color = finish_enlarged(in.uv);
    }
    if finish.sharpen > 0.0 {
        let step = 1.0 / finish.source;
        let up = finish_smooth(in.uv - vec2f(0.0, step.y));
        let down = finish_smooth(in.uv + vec2f(0.0, step.y));
        let left = finish_smooth(in.uv - vec2f(step.x, 0.0));
        let right = finish_smooth(in.uv + vec2f(step.x, 0.0));
        let least = min(color, min(min(up, down), min(left, right)));
        let most = max(color, max(max(up, down), max(left, right)));
        let top = output_encoded(vec3f(finish.peak));
        let room = max(min(least, top - most), vec3f(0.0));
        let calm = sqrt(saturate(room / max(most - least, vec3f(0.02))));
        let detail = color - (up + down + left + right) * 0.25;
        let grain = saturate(abs(dot(detail, vec3f(0.25, 0.5, 0.25))) / max(dot(most - least, vec3f(0.25, 0.5, 0.25)), 0.0001));
        let gain = finish.sharpen * mix(0.35, 1.4, calm.g) * (1.0 - grain * finish.calm);
        let slack = (most - least) * 0.25 * finish.sharpen;
        color = clamp(color + detail * gain, max(least - slack, vec3f(0.0)), min(most + slack, top));
    }
#if ENCODE
    return vec4f(color, alpha);
#else
    return vec4f(output_linear(color), alpha);
#endif
}
