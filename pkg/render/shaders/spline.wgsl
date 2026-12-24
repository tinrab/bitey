struct Spline {
    a: vec2f,
    b: vec2f,
    first: vec2f,
}

fn spline_at(uv: vec2f, size: vec2f) -> Spline {
    let spot = uv * size;
    let cell = floor(spot);
    let off = spot - cell;
    let low = 0.5 * (1.0 - off) * (1.0 - off);
    let high = 0.5 * off * off;
    let middle = 1.0 - low - high;
    var out: Spline;
    out.first = low + 0.5 * middle;
    out.a = (cell - 0.5 + 0.5 * middle / out.first) / size;
    out.b = (cell + 0.5 + high / (1.0 - out.first)) / size;
    return out;
}
