#import bitey::screen

@group(0) @binding(1) var smaa_edge_map: texture_2d<f32>;

#if LOW
const SMAA_REACH: i32 = 8;
#endif
#if MEDIUM
const SMAA_REACH: i32 = 16;
#endif
#if HIGH
const SMAA_REACH: i32 = 24;
#endif
#if ULTRA
const SMAA_REACH: i32 = 64;
#endif

fn smaa_edge(at: vec2i, along: vec2i, across: vec2i) -> vec2f {
    let last = vec2i(textureDimensions(smaa_edge_map));
    if (any(at < vec2i(0)) || any(at >= last)) {
        return vec2f(0.0);
    }
    let edges = textureLoad(smaa_edge_map, at, 0).rg;
    return select(edges.yx, edges.xy, along.x == 0);
}

fn smaa_end(corner: vec2i, along: vec2i, across: vec2i) -> f32 {
    let near = smaa_edge(corner - across, along, across).y > 0.5;
    let far = smaa_edge(corner, along, across).y > 0.5;
    if (near == far) {
        return 0.0;
    }
    let beyond = select(corner + across, corner - across * 2, near);
    let height = select(0.5, 0.125, smaa_edge(beyond, along, across).y > 0.5);
    return select(-height, height, near);
}

fn smaa_crossed(corner: vec2i, along: vec2i, across: vec2i) -> bool {
    return smaa_edge(corner - across, along, across).y > 0.5 || smaa_edge(corner, along, across).y > 0.5;
}

fn smaa_half(height: f32, start: f32, span: f32) -> f32 {
    let from_ = min(start, span * 0.5);
    let to = min(start + 1.0, span * 0.5);
    return height * ((to - from_) - (to * to - from_ * from_) / span);
}

fn smaa_area(at: vec2i, along: vec2i, across: vec2i) -> vec2f {
    var back = 0;
    var back_found = false;
    for (; back < SMAA_REACH; back++) {
        let here = at - along * back;
        if (smaa_crossed(here, along, across)) {
            back_found = true;
            break;
        }
        if (smaa_edge(here - along, along, across).x < 0.5) {
            break;
        }
    }
    var front = 0;
    var front_found = false;
    for (; front < SMAA_REACH; front++) {
        let next = at + along * (front + 1);
        if (smaa_crossed(next, along, across)) {
            front_found = true;
            break;
        }
        if (smaa_edge(next, along, across).x < 0.5) {
            break;
        }
    }
    var first = 0.0;
    var second = 0.0;
    if (back_found) {
        first = smaa_end(at - along * back, along, across);
    }
    if (front_found) {
        second = smaa_end(at + along * (front + 1), along, across);
    }
    let span = f32(back + front + 1);
    let head = smaa_half(first, f32(back), span);
    let tail = smaa_half(second, f32(front), span);
    return vec2f(max(head, 0.0) + max(tail, 0.0), max(-head, 0.0) + max(-tail, 0.0));
}

@fragment
fn smaa_weights(in: ScreenOut) -> @location(0) vec4f {
    let at = vec2i(in.position.xy);
    let edges = textureLoad(smaa_edge_map, at, 0).rg;
    if (edges.x + edges.y < 0.5) {
        discard;
    }
    var weights = vec4f(0.0);
    if (edges.y > 0.5) {
        weights = vec4f(smaa_area(at, vec2i(1, 0), vec2i(0, 1)), weights.zw);
    }
    if (edges.x > 0.5) {
        weights = vec4f(weights.xy, smaa_area(at, vec2i(0, 1), vec2i(1, 0)));
    }
    return weights;
}
