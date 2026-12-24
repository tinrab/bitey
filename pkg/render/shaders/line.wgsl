#import bitey::core
#import bitey::scene_fog
#import bitey::layers

struct LineRow {
    from_x: f32,
    from_y: f32,
    from_z: f32,
    to_x: f32,
    to_y: f32,
    to_z: f32,
    color_r: f32,
    color_g: f32,
    color_b: f32,
    color_a: f32,
    width: f32,
    layers: u32,
    end_r: f32,
    end_g: f32,
    end_b: f32,
    end_a: f32,
    end_width: f32,
    dash: f32,
    gap: f32,
    phase: f32,
    pivot_x: f32,
    pivot_y: f32,
    pivot_z: f32,
    flags: u32,
    before: i32,
    after: i32,
    speed: f32,
    bias: f32,
}

struct LineSet {
    row_x: vec4f,
    row_y: vec4f,
    row_z: vec4f,
    color: vec4f,
    scale: f32,
    layers: u32,
    width: f32,
    bias: f32,
}

const LINE_ROUND: u32 = 1u;
const LINE_IN_WORLD: u32 = 2u;
const LINE_FACING: u32 = 4u;
const LINE_PIXELS: u32 = 8u;
const LINE_FILL: u32 = 16u;
const LINE_ON_TOP: u32 = 32u;
const LINE_ROUND_JOIN: u32 = 64u;
const LINE_BEVEL: u32 = 128u;
const LINE_BY_WIDTH: u32 = 512u;

const TIP_FLAT: u32 = 0u;
const TIP_ROUND: u32 = 1u;
const TIP_MITER: u32 = 2u;
const TIP_BEVEL: u32 = 3u;

@group(3) @binding(0) var<storage, read> line_rows: array<LineRow>;
@group(3) @binding(1) var<storage, read> line_sets: array<LineSet>;

struct LineVertex {
    @builtin(position) position: vec4f,
    @location(0) @interpolate(linear) along: f32,
    @location(1) @interpolate(linear) across: f32,
    @location(2) @interpolate(linear) half_width: f32,
    @location(3) @interpolate(flat) span: f32,
    @location(4) travel: f32,
    @location(5) color: vec4f,
    @location(6) @interpolate(flat) dash: vec2f,
    @location(7) @interpolate(flat) flags: u32,
    @location(8) @interpolate(flat) tips: vec2u,
    @location(9) @interpolate(flat) corners: vec4f,
}

struct LineCorner {
    joined: bool,
    reach: vec2f,
    outward: vec2f,
}

fn pixel_reach(w: f32) -> f32 {
    return 2.0 * w / (view.view_to_clip[1].y * view.size.y);
}

fn biased(clip: vec4f, bias: f32) -> vec4f {
    let near = mix(clip.z * 1.0005, clip.w, clamp(bias, 0.0, 1.0));
    return vec4f(clip.xy, near * (1.0 + clamp(bias, -1.0, 0.0)), clip.w);
}

fn set_point(row: LineSet, p: vec3f) -> vec3f {
    let at = vec4f(p, 1.0);
    return vec3f(dot(row.row_x, at), dot(row.row_y, at), dot(row.row_z, at));
}

fn facing_point(pivot: vec3f, offset: vec3f, scale: f32) -> vec3f {
    let right = vec3f(view.world_to_view[0].x, view.world_to_view[1].x, view.world_to_view[2].x);
    let up = vec3f(view.world_to_view[0].y, view.world_to_view[1].y, view.world_to_view[2].y);
    return pivot + (right * offset.x + up * offset.y) * scale;
}

fn near_share(from_clip: vec4f, to_clip: vec4f) -> f32 {
    let a = from_clip.w - from_clip.z;
    let b = to_clip.w - to_clip.z;
    return select(0.0, a / (a - b), a < 0.0 && b > 0.0);
}

fn on_screen(clip: vec4f) -> vec2f {
    return clip.xy / clip.w * view.size * 0.5;
}

fn line_corner(before: vec2f, at: vec2f, after: vec2f, reach: f32) -> LineCorner {
    var out: LineCorner;
    out.joined = false;
    let into = at - before;
    let away = after - at;
    let a = length(into);
    let b = length(away);
    if min(a, b) < 0.0001 {
        return out;
    }
    let d = into / a;
    let e = away / b;
    let open = 1.0 + dot(d, e);
    let turn = d.x * e.y - d.y * e.x;
    if open < 0.125 || abs(turn) / open * reach > min(a, b) {
        return out;
    }
    out.joined = true;
    out.reach = vec2f(-d.y - e.y, d.x + e.x) / open;
    out.outward = -sign(turn) * normalize(out.reach);
    return out;
}

fn neighbor_clip(row: LineRow, line_set: LineSet, start: bool, near: vec4f) -> vec4f {
    let p = select(vec3f(row.to_x, row.to_y, row.to_z), vec3f(row.from_x, row.from_y, row.from_z), start);
    let clip = view.world_to_clip * vec4f(set_point(line_set, p), 1.0);
    return mix(clip, near, near_share(clip, near));
}

@vertex
fn line_vertex(@builtin(vertex_index) index: u32, @builtin(instance_index) instance: u32) -> LineVertex {
    let vertex = index % 6u;
    let line_set = line_sets[index / 6u];
    let row = line_rows[instance];
    let start_color = vec4f(row.color_r, row.color_g, row.color_b, row.color_a) * line_set.color;
    let end_color = vec4f(row.end_r, row.end_g, row.end_b, row.end_a) * line_set.color;
    let pivot = set_point(line_set, vec3f(row.pivot_x, row.pivot_y, row.pivot_z));
    let facing = (row.flags & LINE_FACING) != 0u;
    var from_world = vec3f(row.from_x, row.from_y, row.from_z);
    var to_world = vec3f(row.to_x, row.to_y, row.to_z);
    var out: LineVertex;
    out.position = vec4f(-2.0, -2.0, 0.0, 1.0);
    out.along = 0.0;
    out.across = 0.0;
    out.half_width = 1.0;
    out.span = 1.0;
    out.travel = 0.0;
    out.color = start_color;
    out.dash = vec2f(0.0);
    out.flags = row.flags;
    out.tips = vec2u(0u);
    out.corners = vec4f(0.0);
    if (row.layers & view.plain_layers) == 0u || (line_set.layers & view.layers) == 0u {
        return out;
    }
    if (row.flags & LINE_FILL) != 0u {
        if vertex > 2u {
            return out;
        }
        var corner = pivot;
        if vertex == 0u {
            corner = set_point(line_set, from_world);
        } else if vertex == 1u {
            corner = set_point(line_set, to_world);
        }
        let clip = view.world_to_clip * vec4f(corner, 1.0);
        out.position = biased(clip, row.bias + line_set.bias);
        return out;
    }
    if facing {
        let center = view.world_to_clip * vec4f(pivot, 1.0);
        if center.w <= 0.0 {
            return out;
        }
        let scale = select(line_set.scale, pixel_reach(center.w), (row.flags & LINE_PIXELS) != 0u);
        from_world = facing_point(pivot, from_world, scale);
        to_world = facing_point(pivot, to_world, scale);
    } else {
        from_world = set_point(line_set, from_world);
        to_world = set_point(line_set, to_world);
    }
    let length_world = distance(from_world, to_world);
    let from_whole = view.world_to_clip * vec4f(from_world, 1.0);
    let to_whole = view.world_to_clip * vec4f(to_world, 1.0);
    if from_whole.w < from_whole.z && to_whole.w < to_whole.z {
        return out;
    }
    let from_part = near_share(from_whole, to_whole);
    let to_part = 1.0 - near_share(to_whole, from_whole);
    let from_clip = mix(from_whole, to_whole, from_part);
    let to_clip = mix(from_whole, to_whole, to_part);
    let is_end = ((0x32u >> vertex) & 1u) == 1u;
    let side = f32((0x2Cu >> vertex) & 1u) * 2.0 - 1.0;
    let from_screen = on_screen(from_clip);
    let to_screen = on_screen(to_clip);
    let way = to_screen - from_screen;
    let span = length(way);
    let direction = select(vec2f(1.0, 0.0), way / max(span, 0.0001), span > 0.0001);
    let normal = vec2f(-direction.y, direction.x);
    let base = select(from_clip, to_clip, is_end);
    let part = select(from_part, to_part, is_end);
    var start_width = mix(row.width, row.end_width, from_part);
    var end_width = mix(row.width, row.end_width, to_part);
    start_width *= line_set.width;
    end_width *= line_set.width;
    if (row.flags & LINE_IN_WORLD) != 0u {
        start_width *= line_set.scale / pixel_reach(from_clip.w);
        end_width *= line_set.scale / pixel_reach(to_clip.w);
    }
    let start_reach = max(start_width, 0.0) * 0.5 + 0.5;
    let end_reach = max(end_width, 0.0) * 0.5 + 0.5;
    let half_width = max(select(start_width, end_width, is_end), 0.0) * 0.5;
    let reach = half_width + 0.5;
    let count = i32(arrayLength(&line_rows));
    let tip = select(TIP_FLAT, TIP_ROUND, (row.flags & LINE_ROUND) != 0u);
    var kind = TIP_MITER;
    if (row.flags & LINE_ROUND_JOIN) != 0u {
        kind = TIP_ROUND;
    } else if (row.flags & LINE_BEVEL) != 0u {
        kind = TIP_BEVEL;
    }
    out.tips = vec2u(tip);
    let cap = select(0.5, reach, tip == TIP_ROUND);
    var shift = normal * side * reach + direction * select(-cap, cap, is_end);
    let before = i32(instance) + row.before;
    if row.before != 0 && !facing && from_part == 0.0 && before >= 0 && before < count {
        let other = neighbor_clip(line_rows[before], line_set, true, from_clip);
        let corner = line_corner(on_screen(other), from_screen, to_screen, start_reach);
        if corner.joined {
            out.tips.x = kind;
            out.corners.x = dot(corner.outward, direction);
            out.corners.y = dot(corner.outward, normal);
            if !is_end {
                shift = corner.reach * side * reach;
            }
        } else if (row.flags & LINE_BEVEL) == 0u {
            out.tips.x = TIP_ROUND;
            if !is_end {
                shift = normal * side * reach - direction * reach;
            }
        }
    }
    let after = i32(instance) + row.after;
    if row.after != 0 && !facing && to_part == 1.0 && after >= 0 && after < count {
        let other = neighbor_clip(line_rows[after], line_set, false, to_clip);
        let corner = line_corner(from_screen, to_screen, on_screen(other), end_reach);
        if corner.joined {
            out.tips.y = kind;
            out.corners.z = dot(corner.outward, direction);
            out.corners.w = dot(corner.outward, normal);
            if is_end {
                shift = corner.reach * side * reach;
            }
        } else if (row.flags & LINE_BEVEL) == 0u {
            out.tips.y = TIP_ROUND;
            if is_end {
                shift = normal * side * reach + direction * reach;
            }
        }
    }
    let slide = dot(shift, direction);
    let per_pixel = length_world * (to_part - from_part) / max(span, 0.0001);
    out.position = biased(vec4f(base.xy + shift / (view.size * 0.5) * base.w, base.zw), row.bias + line_set.bias);
    out.along = select(0.0, span, is_end) + slide;
    out.across = dot(shift, normal);
    out.half_width = half_width;
    out.span = span;
    var dash_unit = line_set.scale;
    if (row.flags & LINE_BY_WIDTH) != 0u {
        dash_unit = max(start_width, end_width) * pixel_reach(mix(from_clip.w, to_clip.w, 0.5));
    }
    out.travel = row.phase * line_set.scale - row.speed * view.time * dash_unit + part * length_world + slide * per_pixel;
    out.color = mix(start_color, end_color, part);
    out.dash = vec2f(row.dash, row.gap) * dash_unit;
    return out;
}

fn tip_cover(tip: u32, outward: vec2f, beyond: f32, along: f32, across: f32, half_width: f32) -> f32 {
    if tip == TIP_ROUND && beyond > 0.0 {
        return half_width + 0.5 - length(vec2f(beyond, across));
    }
    if tip == TIP_BEVEL && dot(vec2f(along, across), outward) > 0.0 {
        return half_width * abs(outward.y) + 0.5 - dot(vec2f(along, across), outward);
    }
    return 1.0;
}

fn corner_zone(outward: vec2f, half_width: f32) -> f32 {
    return half_width * abs(outward.x) / max(abs(outward.y), 0.05);
}

fn corner_travel(in: LineVertex, step: f32) -> f32 {
    if in.along < corner_zone(in.corners.xy, in.half_width) {
        return in.travel - in.along * step;
    }
    if in.span - in.along < corner_zone(in.corners.zw, in.half_width) {
        return in.travel + (in.span - in.along) * step;
    }
    return in.travel;
}

fn dot_reach(outward: vec2f, half_width: f32) -> f32 {
    return select(0.5, half_width + 0.5, abs(outward.y) > 0.95);
}

@fragment
fn line_fragment(in: LineVertex) -> @location(0) vec4f {
    let step = max(length(vec2f(dpdx(in.travel), dpdy(in.travel))), 0.0000001);
    var cover = 1.0;
    if (in.flags & LINE_FILL) == 0u {
        let round = (in.flags & LINE_ROUND) != 0u;
        var edge = in.half_width + 0.5 - abs(in.across);
        edge = min(edge, tip_cover(in.tips.x, in.corners.xy, -in.along, in.along, in.across, in.half_width));
        edge = min(edge, tip_cover(in.tips.y, in.corners.zw, in.along - in.span, in.along - in.span, in.across, in.half_width));
        let period = in.dash.x + in.dash.y;
        var faint = 1.0;
        if in.dash.y > 0.0 {
            let travel = select(corner_travel(in, step), in.travel, round);
            let place = travel - floor(travel / period) * period;
            let after = place - in.dash.x;
            let before = period - place;
            let inside = min(place, in.dash.x - place);
            let away = select(min(after, before), -inside, place < in.dash.x) / step;
            let merged = 1.0 - smoothstep(1.5, 4.0, period / step);
            if round {
                if away > 0.0 {
                    let nearest = in.along + select(-away, away, before < after);
                    let kept = nearest > -dot_reach(in.corners.xy, in.half_width) && nearest < in.span + dot_reach(in.corners.zw, in.half_width);
                    let beyond = select(1000.0, away, kept) * (1.0 - merged);
                    edge = min(edge, in.half_width + 0.5 - length(vec2f(beyond, in.across)));
                }
                faint = mix(1.0, clamp((in.dash.x / step + in.half_width * 2.0) / (period / step), 0.0, 1.0), merged);
            } else {
                faint = mix(clamp(0.5 - away, 0.0, 1.0), in.dash.x / period, merged);
            }
        }
        cover = clamp(edge, 0.0, 1.0) * min(in.half_width * 2.0 + 0.5, 1.0) * faint;
    }
    let alpha = in.color.a * cover;
    let color = vec4f(in.color.rgb * alpha, alpha);
    if (in.flags & LINE_ON_TOP) != 0u {
        return layered(painted(color), vec4f(in.position.xy, 1.0, 1.0));
    }
    return layered(painted(pixel_fog(color, in.position)), in.position);
}
