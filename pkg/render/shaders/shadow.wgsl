#import bitey::noise

struct ShadowRow {
    matrix: mat4x4f,
    rect: vec4f,
    texel: f32,
    until: f32,
    layer: u32,
    bias: f32,
    normal_bias: f32,
    spread: f32,
    near: f32,
    deep: f32,
}

@group(1) @binding(3) var<uniform> shadow_rows: array<ShadowRow, 512>;
@group(1) @binding(4) var shadow_cascades: texture_depth_2d_array;
@group(1) @binding(5) var shadow_atlas: texture_depth_2d;
@group(1) @binding(6) var shadow_sampler: sampler_comparison;

const NO_SHADOW: u32 = 0xffffffffu;
const SOFT_LOOKS: u32 = 24u;
const SOFT_TAPS: u32 = 48u;
const GOLDEN: mat2x2f = mat2x2f(vec2f(-0.73736888, 0.67549029), vec2f(-0.67549029, -0.73736888));

var<private> shadows_ignored: bool;
var<private> shadow_turn: f32 = 0.0;
var<private> shadow_side: f32 = 0.0;

struct ShadowKernel {
    at: array<vec2f, 3>,
    weight: array<vec2f, 3>,
}

fn shadow_kernel(place: vec2f) -> ShadowKernel {
    let base = floor(place) + 0.5;
    let t = place - base;
    var out: ShadowKernel;
    out.weight[0] = (1.5 - t) * 0.25;
    out.weight[1] = vec2f(0.25);
    out.weight[2] = (1.5 + t) * 0.25;
    out.at[0] = base - 2.0 + 1.0 / (1.5 - t);
    out.at[1] = base;
    out.at[2] = base + 2.0 - 1.0 / (1.5 + t);
    return out;
}

fn shadow_slope(normal: vec3f, to_light: vec3f) -> f32 {
    let toward = saturate(dot(normal, to_light));
    return sqrt(1.0 - toward * toward);
}

fn shadow_moved(position: vec3f, normal: vec3f, to_light: vec3f, texel: f32, bias: f32, normal_bias: f32) -> vec3f {
    return position + normal * texel * normal_bias * (0.3 + 1.5 * shadow_slope(normal, to_light)) + to_light * texel * bias;
}

fn cascade_slope(row: u32, normal: vec3f) -> vec2f {
    let matrix = shadow_rows[row].matrix;
    let right = vec3f(matrix[0].x, matrix[1].x, matrix[2].x);
    let up = vec3f(matrix[0].y, matrix[1].y, matrix[2].y);
    let back = vec3f(matrix[0].z, matrix[1].z, matrix[2].z);
    let facing = max(dot(normal, back) / length(back), 0.05);
    return 2.0 * length(back) / (dot(right, right) * facing) * vec2f(-dot(normal, right), dot(normal, up));
}

fn cascade_filtered(layer: u32, uv: vec2f, depth: f32, slope: vec2f) -> f32 {
    let size = vec2f(textureDimensions(shadow_cascades).xy);
    let kernel = shadow_kernel(uv * size);
    var sum = 0.0;
    for (var y = 0u; y < 3u; y += 1u) {
        for (var x = 0u; x < 3u; x += 1u) {
            let at = vec2f(kernel.at[x].x, kernel.at[y].y) / size;
            sum += kernel.weight[x].x * kernel.weight[y].y * textureSampleCompareLevel(shadow_cascades, shadow_sampler, at, layer, depth + dot(slope, at - uv));
        }
    }
    return sum;
}

fn soft_offset(way: vec2f, index: u32, count: u32) -> vec2f {
    let shift = vec2f(shadow_turn - 0.5, shadow_side - 0.5) * (4.0 / f32(count));
    return way * sqrt((f32(index) + 0.5) / f32(count)) + shift;
}

fn cascade_soft(row: u32, uv: vec2f, depth: f32, slope: vec2f) -> f32 {
    let layer = shadow_rows[row].layer;
    let deep = shadow_rows[row].deep;
    let spread = shadow_rows[row].spread;
    let size = vec2f(textureDimensions(shadow_cascades).xy);
    let to_map = 1.0 / (shadow_rows[row].texel * size.x);
    let widest = min(spread * (1.0 - depth) * deep * to_map, 0.08);
    let least = 2.0 / size.x;
    var turn = vec2f(1.0, 0.0);
    let look = max(widest, least);
    var blockers = 0.0;
    var total = 0.0;
    for (var i = 0u; i < SOFT_LOOKS; i += 1u) {
        let offset = soft_offset(turn, i, SOFT_LOOKS) * look;
        turn = GOLDEN * turn;
        let at = clamp(vec2i((uv + offset) * size), vec2i(0), vec2i(size) - 1);
        let found = textureLoad(shadow_cascades, at, layer, 0);
        if found > depth + dot(slope, offset) + 0.00001 {
            blockers += found;
            total += 1.0;
        }
    }
    if total <= 0.0 {
        return 1.0;
    }
    let gap = max(blockers / total - depth, 0.0) * deep;
    let radius = clamp(spread * gap * to_map, least, look);
    var sum = 0.0;
    for (var i = 0u; i < SOFT_TAPS; i += 1u) {
        let offset = soft_offset(turn, i, SOFT_TAPS) * radius;
        turn = GOLDEN * turn;
        sum += textureSampleCompareLevel(shadow_cascades, shadow_sampler, uv + offset, layer, depth + dot(slope, offset));
    }
    return sum / f32(SOFT_TAPS);
}

fn cascade_lit(row: u32, position: vec3f, normal: vec3f, to_light: vec3f, soft: bool) -> f32 {
    let texel = shadow_rows[row].texel;
    let moved = shadow_moved(position, normal, to_light, texel, shadow_rows[row].bias, shadow_rows[row].normal_bias);
    let clip = shadow_rows[row].matrix * vec4f(moved, 1.0);
    let uv = vec2f(clip.x, -clip.y) * 0.5 + 0.5;
    if any(uv <= vec2f(0.0)) || any(uv >= vec2f(1.0)) || clip.z >= 1.0 || clip.z <= 0.0 {
        return 1.0;
    }
    let slope = cascade_slope(row, normal);
#if !NO_SOFT_SHADOWS
    if soft && shadow_rows[row].spread > 0.0 {
        return cascade_soft(row, uv, clip.z, slope);
    }
#endif
    return cascade_filtered(shadow_rows[row].layer, uv, clip.z, slope);
}

fn sun_lit(first: u32, count: u32, depth: f32, position: vec3f, normal: vec3f, to_light: vec3f, soft: bool) -> f32 {
    if count == 0u || shadows_ignored {
        return 1.0;
    }
    var sum = 0.0;
    var left = 1.0;
    for (var i = 0u; i < count; i += 1u) {
        let until = shadow_rows[first + i].until;
        if depth >= until {
            continue;
        }
        let open = cascade_lit(first + i, position, normal, to_light, soft);
        if left < 1.0 {
            return sum + open * left;
        }
        let fades = shadow_rows[first + i].near;
        left = saturate((depth - until * (1.0 - fades)) / (until * fades));
        sum = open * (1.0 - left);
        if left <= 0.0 || left >= 1.0 {
            break;
        }
    }
    return sum + left;
}

fn sun_open(first: u32, count: u32, depth: f32, position: vec3f) -> f32 {
    for (var i = 0u; i < count; i += 1u) {
        if depth >= shadow_rows[first + i].until {
            continue;
        }
        let clip = shadow_rows[first + i].matrix * vec4f(position, 1.0);
        let uv = vec2f(clip.x, -clip.y) * 0.5 + 0.5;
        if any(uv <= vec2f(0.0)) || any(uv >= vec2f(1.0)) || clip.z >= 1.0 || clip.z <= 0.0 {
            return 1.0;
        }
        return textureSampleCompareLevel(shadow_cascades, shadow_sampler, uv, shadow_rows[first + i].layer, clip.z);
    }
    return 1.0;
}

fn cube_face(v: vec3f) -> u32 {
    let a = abs(v);
    if a.x >= a.y && a.x >= a.z {
        return select(1u, 0u, v.x > 0.0);
    }
    if a.y >= a.z {
        return select(3u, 2u, v.y > 0.0);
    }
    return select(5u, 4u, v.z > 0.0);
}

struct AtlasPlace {
    at: vec2f,
    depth: f32,
    along: f32,
    row: u32,
}

fn atlas_place(first: u32, faces: bool, light: vec3f, position: vec3f) -> AtlasPlace {
    var out: AtlasPlace;
    out.row = first;
    if faces {
        out.row += cube_face(position - light);
    }
    let clip = shadow_rows[out.row].matrix * vec4f(position, 1.0);
    out.along = clip.w;
    if clip.w <= 0.0 {
        return out;
    }
    let point = clip.xyz / clip.w;
    let rect = shadow_rows[out.row].rect;
    let size = vec2f(textureDimensions(shadow_atlas));
    let inside = vec2f(point.x, -point.y) * 0.5 + 0.5;
    out.at = clamp((rect.xy + inside * rect.zw) * size, rect.xy * size + 3.0, (rect.xy + rect.zw) * size - 3.0);
    out.depth = point.z;
    return out;
}

fn atlas_scale(height: f32, toward: f32) -> f32 {
    return clamp(height / min(toward, -0.0001), 0.02, 8.0);
}

fn atlas_moved(row: u32, point: vec4f, step: vec3f) -> vec3f {
    let next = shadow_rows[row].matrix * vec4f(step, 0.0) + point;
    let size = vec2f(textureDimensions(shadow_atlas));
    let move_by = next.xyz / next.w - point.xyz / point.w;
    return vec3f(vec2f(move_by.x, -move_by.y) * 0.5 * shadow_rows[row].rect.zw * size, move_by.z);
}

fn atlas_slope(row: u32, position: vec3f, normal: vec3f, to_light: vec3f, texel: f32) -> vec2f {
    let point = shadow_rows[row].matrix * vec4f(position, 1.0);
    let hint = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(normal.y) > 0.9);
    let side = normalize(cross(hint, normal));
    let first = atlas_moved(row, point, side * texel);
    let second = atlas_moved(row, point, cross(normal, side) * texel);
    let area = first.x * second.y - first.y * second.x;
    if abs(area) < 0.02 || dot(normal, to_light) <= 0.0 {
        return vec2f(0.0);
    }
    return vec2f(first.z * second.y - second.z * first.y, second.z * first.x - first.z * second.x) / area;
}

fn atlas_soft(first: u32, faces: bool, light: vec3f, position: vec3f, normal: vec3f, to_light: vec3f, radius: f32, texel: f32) -> f32 {
    let size = vec2f(textureDimensions(shadow_atlas));
    let ray = position - light;
    let height = dot(ray, normal);
    let hint = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(to_light.y) > 0.9);
    let right = normalize(cross(hint, to_light));
    let up = cross(to_light, right);
    let reach = length(ray);
    let look = clamp(radius * 2.0, texel * 2.0, reach * 0.35);
    var turn = vec2f(1.0, 0.0);
    var share = 0.0;
    var total = 0.0;
    for (var i = 0u; i < SOFT_LOOKS; i += 1u) {
        let offset = soft_offset(turn, i, SOFT_LOOKS) * look;
        turn = GOLDEN * turn;
        let aimed = ray + right * offset.x + up * offset.y;
        let scale = atlas_scale(height, dot(aimed, normal));
        let place = atlas_place(first, faces, light, light + aimed * scale);
        if place.along <= 0.0 {
            continue;
        }
        let found = textureLoad(shadow_atlas, vec2i(place.at), 0);
        if found > place.depth * 1.001 {
            share += place.depth / found;
            total += 1.0;
        }
    }
    if total <= 0.0 {
        return 1.0;
    }
    let closer = share / total;
    let wide = clamp(radius * (1.0 - closer) / max(closer, 0.05), texel * 1.5, look);
    var sum = 0.0;
    for (var i = 0u; i < SOFT_TAPS; i += 1u) {
        let offset = soft_offset(turn, i, SOFT_TAPS) * wide;
        turn = GOLDEN * turn;
        let aimed = ray + right * offset.x + up * offset.y;
        let scale = atlas_scale(height, dot(aimed, normal));
        let place = atlas_place(first, faces, light, light + aimed * scale);
        if place.along <= 0.0 {
            sum += 1.0;
            continue;
        }
        sum += textureSampleCompareLevel(shadow_atlas, shadow_sampler, place.at / size, place.depth);
    }
    return sum / f32(SOFT_TAPS);
}

fn atlas_lit(first: u32, faces: bool, light: vec3f, axis: vec3f, position: vec3f, normal: vec3f, to_light: vec3f, radius: f32) -> f32 {
    if shadows_ignored {
        return 1.0;
    }
    let from_light = position - light;
    let away = abs(from_light);
    let along = select(dot(axis, from_light), max(away.x, max(away.y, away.z)), faces);
    let texel = shadow_rows[first].texel * along;
    let moved = shadow_moved(position, normal, to_light, texel, shadow_rows[first].bias, shadow_rows[first].normal_bias);
#if !NO_SOFT_SHADOWS
    if radius > 0.0 {
        return atlas_soft(first, faces, light, moved, normal, to_light, radius, texel);
    }
#endif
    let place = atlas_place(first, faces, light, moved);
    if place.along <= 0.0 {
        return 1.0;
    }
    let size = vec2f(textureDimensions(shadow_atlas));
    let slope = atlas_slope(place.row, moved, normal, to_light, texel);
    let kernel = shadow_kernel(place.at);
    var sum = 0.0;
    for (var y = 0u; y < 3u; y += 1u) {
        for (var x = 0u; x < 3u; x += 1u) {
            let at = vec2f(kernel.at[x].x, kernel.at[y].y);
            sum += kernel.weight[x].x * kernel.weight[y].y * textureSampleCompareLevel(shadow_atlas, shadow_sampler, at / size, place.depth + dot(slope, at - place.at));
        }
    }
    return sum;
}

fn atlas_open(first: u32, faces: bool, light: vec3f, position: vec3f) -> f32 {
    let place = atlas_place(first, faces, light, position);
    if place.along <= 0.0 {
        return 1.0;
    }
    return textureSampleCompareLevel(shadow_atlas, shadow_sampler, place.at / vec2f(textureDimensions(shadow_atlas)), place.depth);
}
