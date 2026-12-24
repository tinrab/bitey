#import bitey::screen
#import bitey::effect

@group(0) @binding(1) var blur_depth: texture_depth_2d;
@group(0) @binding(2) var blur_source: texture_2d<f32>;

@fragment
fn occlusion_blur(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.position.xy);
    let full = vec2i(textureDimensions(blur_depth)) - 1;
    let last = vec2i(textureDimensions(blur_source)) - 1;
    let here = textureLoad(blur_depth, min(at * 2, full), 0);
    if (here <= 0.0) {
        return vec4f(1.0);
    }
    let across = textureLoad(blur_depth, min(at * 2 + vec2i(2, 0), full), 0) - here;
    let along = textureLoad(blur_depth, min(at * 2 + vec2i(0, 2), full), 0) - here;
    let back_across = here - textureLoad(blur_depth, clamp(at * 2 - vec2i(2, 0), vec2i(0), full), 0);
    let back_along = here - textureLoad(blur_depth, clamp(at * 2 - vec2i(0, 2), vec2i(0), full), 0);
    let slope = vec2f(select(back_across, across, abs(across) < abs(back_across)), select(back_along, along, abs(along) < abs(back_along)));
    var sum = 0.0;
    var total = 0.0;
    let start = clamp(at - 2, vec2i(0), max(last - 3, vec2i(0)));
    for (var y = 0; y < 4; y++) {
        for (var x = 0; x < 4; x++) {
            let tap = min(start + vec2i(x, y), last);
            let there = textureLoad(blur_depth, min(tap * 2, full), 0);
            let expected = here + dot(slope, vec2f(tap - at));
            let weight = max(0.0, 1.0 - abs(there - expected) / here * 30.0) + 0.0001;
            sum += textureLoad(blur_source, tap, 0).r * weight;
            total += weight;
        }
    }
    return vec4f(sum / total);
}
