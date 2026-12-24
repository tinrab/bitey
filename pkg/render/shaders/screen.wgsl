struct ScreenOut {
    @builtin(position) position: vec4f,
    @location(0) uv: vec2f,
}

@vertex
fn screen_vertex(@builtin(vertex_index) index: u32) -> ScreenOut {
    let uv = vec2f(f32(index & 2u), f32((index << 1u) & 2u));
    var out: ScreenOut;
    out.position = vec4f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
    out.uv = uv;
    return out;
}
