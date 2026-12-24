fn output_encoded(color: vec3f) -> vec3f {
    let low = color * 12.92;
    let high = 1.055 * pow(max(color, vec3f(0.0)), vec3f(1.0 / 2.4)) - 0.055;
    return select(high, low, color <= vec3f(0.0031308));
}

fn output_linear(shown: vec3f) -> vec3f {
    let low = shown / 12.92;
    let high = pow((max(shown, vec3f(0.0)) + 0.055) / 1.055, vec3f(2.4));
    return select(high, low, shown <= vec3f(0.04045));
}

fn output_color(color: vec3f) -> vec3f {
#if ENCODE
    return output_encoded(color);
#else
    return color;
#endif
}
