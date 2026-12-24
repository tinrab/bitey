#import bitey::screen
#import bitey::output

@group(0) @binding(2) var smaa_color: texture_2d<f32>;
@group(0) @binding(1) var smaa_weight_map: texture_2d<f32>;

fn smaa_weight(at: vec2i) -> vec4f {
    if (any(at >= vec2i(textureDimensions(smaa_weight_map)))) {
        return vec4f(0.0);
    }
    return textureLoad(smaa_weight_map, at, 0);
}

fn smaa_near(at: vec2i) -> vec3f {
    return textureLoad(smaa_color, clamp(at, vec2i(0), vec2i(textureDimensions(smaa_color)) - 1), 0).rgb;
}

@fragment
fn smaa_blend(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.uv * vec2f(textureDimensions(smaa_color)));
    let color = textureLoad(smaa_color, at, 0);
    let own = smaa_weight(at);
    let up = own.g;
    let left = own.a;
    let down = smaa_weight(at + vec2i(0, 1)).r;
    let right = smaa_weight(at + vec2i(1, 0)).b;
    var mixed = color.rgb;
    if (max(left, right) > max(up, down)) {
        mixed = color.rgb * (1.0 - left - right) + smaa_near(at + vec2i(-1, 0)) * left + smaa_near(at + vec2i(1, 0)) * right;
    } else if (up + down > 0.0) {
        mixed = color.rgb * (1.0 - up - down) + smaa_near(at + vec2i(0, -1)) * up + smaa_near(at + vec2i(0, 1)) * down;
    }
    return vec4f(output_color(mixed), color.a);
}
