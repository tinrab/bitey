fn light_falloff(squared: f32, range: f32) -> f32 {
    let ratio = squared / max(range * range, 0.000001);
    let window = saturate(1.0 - ratio * ratio);
    return window * window / max(squared, 0.0001);
}
