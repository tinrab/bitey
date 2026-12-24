#import bitey::core
#import bitey::scene_fog

struct GridRow {
    origin: vec3f,
    cell: f32,
    x: vec3f,
    every: f32,
    y: vec3f,
    width: f32,
    color: vec4f,
    major: vec4f,
    x_color: vec4f,
    y_color: vec4f,
    reach: f32,
    zoom: u32,
    layers: u32,
    spare: u32,
}

@group(3) @binding(0) var<storage, read> grid_rows: array<GridRow>;

struct GridVertex {
    @builtin(position) position: vec4f,
    @location(0) uv: vec2f,
    @location(1) @interpolate(flat) row: u32,
}

struct GridPixel {
    @location(0) color: vec4f,
    @builtin(frag_depth) depth: f32,
}

@vertex
fn grid_vertex(@builtin(vertex_index) vertex: u32, @builtin(instance_index) instance: u32) -> GridVertex {
    var out: GridVertex;
    out.position = screen_corner(vertex);
    out.uv = vec2f(out.position.x * 0.5 + 0.5, 0.5 - out.position.y * 0.5);
    out.row = instance;
    if (grid_rows[instance].layers & view.layers) == 0u {
        out.position = vec4f(-2.0, -2.0, 0.0, 1.0);
    }
    return out;
}

fn grid_line(place: f32, size: f32, pixel: f32, width: f32) -> f32 {
    let away = abs(place - round(place / size) * size) / pixel;
    return clamp(width * 0.5 + 0.5 - away, 0.0, 1.0);
}

fn grid_axis(row: GridRow, place: f32, pixel: f32, axis: vec4f) -> vec4f {
    var size = row.cell;
    var blend = 0.0;
    var kept = 1.0;
    let crowd = pixel * 6.0 / row.cell;
    if row.zoom != 0u {
        let level = max(log(max(crowd, 0.000001)) / log(row.every), 0.0);
        size = row.cell * pow(row.every, floor(level));
        blend = fract(level);
    } else {
        kept = 1.0 - smoothstep(0.5, 3.0, crowd);
        blend = smoothstep(0.5, 1.0, crowd);
    }
    let fine = grid_line(place, size, pixel, row.width) * (1.0 - blend);
    let middle = grid_line(place, size * row.every, pixel, row.width);
    let coarse = grid_line(place, size * row.every * row.every, pixel, row.width);
    var color = vec4f(row.color.rgb, row.color.a * fine);
    if middle > 0.0 {
        var tint = row.major;
        if row.zoom != 0u {
            tint = mix(row.major, row.color, blend);
        }
        color = mix(vec4f(tint.rgb, color.a), tint, middle);
    }
    if coarse > 0.0 && row.zoom != 0u {
        color = mix(vec4f(row.major.rgb, color.a), row.major, coarse);
    }
    color.a *= kept;
    let center = clamp(row.width * 0.5 + 1.0 - abs(place) / pixel, 0.0, 1.0) * step(0.001, axis.a);
    return mix(vec4f(mix(color.rgb, axis.rgb, step(0.001, center)), color.a), axis, center);
}

fn grid_over(front: vec4f, back: vec4f) -> vec4f {
    return front + back * (1.0 - front.a);
}

@fragment
fn grid_fragment(in: GridVertex) -> GridPixel {
    let row = grid_rows[in.row];
    let normal = normalize(cross(row.x, row.y));
    let near = world_at(in.uv, 1.0);
    let way = normalize(world_at(in.uv, 0.5) - near);
    let slope = dot(normal, way);
    let height = dot(normal, row.origin - near);
    let safe_slope = select(slope, 0.0000001, abs(slope) < 0.0000001);
    let away = height / safe_slope;
    let point = near + way * away;
    let local = point - row.origin;
    let place = vec2f(dot(local, row.x) / dot(row.x, row.x), dot(local, row.y) / dot(row.y, row.y));
    let dx = dpdx(place);
    let dy = dpdy(place);
    let pixel = max(vec2f(length(vec2f(dx.x, dy.x)), length(vec2f(dx.y, dy.y))), vec2f(0.0000001));
    var out: GridPixel;
    out.color = vec4f(0.0);
    out.depth = 0.0;
    if away < 0.0 {
        discard;
    }
    let clip = view.world_to_clip * vec4f(point, 1.0);
    let depth = clip.z / clip.w;
    if clip.w <= 0.0 || depth < 0.0 || depth > 1.0 {
        discard;
    }
    let across = grid_axis(row, place.x, pixel.x, row.y_color);
    let along = grid_axis(row, place.y, pixel.y, row.x_color);
    let first = vec4f(across.rgb * across.a, across.a);
    let second = vec4f(along.rgb * along.a, along.a);
    var fade = 1.0;
    if row.reach > 0.0 {
        let under = view.eye - normal * dot(normal, view.eye - row.origin);
        fade = 1.0 - smoothstep(0.0, 1.0, distance(point, under) / row.reach);
    }
    if view.view_to_clip[3].w == 0.0 {
        fade *= smoothstep(0.0, 0.06, abs(slope));
    }
    let across_wins = first.a > second.a;
    let color = grid_over(select(second, first, across_wins), select(first, second, across_wins)) * fade;
    if color.a < 0.002 {
        discard;
    }
    out.color = painted(scene_fog(color, point));
    out.depth = min(depth * 1.0005, 1.0);
    return out;
}
