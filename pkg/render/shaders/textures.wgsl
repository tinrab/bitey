@group(0) @binding(8) var repeat_sampler: sampler;
@group(0) @binding(9) var clamp_sampler: sampler;
@group(0) @binding(10) var nearest_sampler: sampler;

const PICTURE_SLOT: u32 = 0xffffu;
const PICTURE_WAYS: u32 = 30u;

fn picture_mode(slot: u32) -> u32 {
    return (slot >> 16u) & 127u;
}

fn texture_is_crisp(slot: u32) -> bool {
    return slot > PICTURE_SLOT && picture_mode(slot) >= PICTURE_WAYS;
}

#if BOUND
@group(0) @binding(7) var<uniform> picture_places: array<vec4u, 18>;
#if !LACKS_0
@group(0) @binding(11) var picture_0: texture_2d<f32>;
#endif
#if !LACKS_1
@group(0) @binding(12) var picture_1: texture_2d<f32>;
#endif
#if !LACKS_2
@group(0) @binding(13) var picture_2: texture_2d<f32>;
#endif
#if !LACKS_3
@group(0) @binding(14) var picture_3: texture_2d<f32>;
#endif
#if !LACKS_4
@group(0) @binding(15) var picture_4: texture_2d<f32>;
#endif
#if !LACKS_0
@group(0) @binding(16) var picture_sampler_0: sampler;
#endif
#if !LACKS_1
@group(0) @binding(17) var picture_sampler_1: sampler;
#endif
#if !LACKS_2
@group(0) @binding(18) var picture_sampler_2: sampler;
#endif
#if !LACKS_3
@group(0) @binding(19) var picture_sampler_3: sampler;
#endif
#if !LACKS_4
@group(0) @binding(20) var picture_sampler_4: sampler;
#endif
@group(0) @binding(21) var picture_stack: texture_2d_array<f32>;

const PICTURE_STACKED: u32 = 8u;
const PICTURE_NOWHERE: u32 = 255u;

fn picture_place(slot: u32) -> u32 {
    let wanted = slot & PICTURE_SLOT;
    if picture_places[0].x == wanted {
        return 0u;
    }
    if picture_places[0].y == wanted {
        return 1u;
    }
    if picture_places[0].z == wanted {
        return 2u;
    }
    if picture_places[0].w == wanted {
        return 3u;
    }
    if picture_places[1].x == wanted {
        return 4u;
    }
    for (var i = 0u; i < 8u; i += 1u) {
        let same = picture_places[i + 2u] == vec4u(wanted);
        if any(same) {
            return PICTURE_STACKED + i * 4u + select(select(select(3u, 2u, same.z), 1u, same.y), 0u, same.x);
        }
    }
    return PICTURE_NOWHERE;
}

fn picture_blank(slot: u32) -> vec4f {
    return select(vec4f(1.0), vec4f(0.5, 0.5, 1.0, 1.0), slot == 1u);
}

fn stacked_axis(at: f32, way: u32) -> f32 {
    if way == 1u {
        return abs(at - 2.0 * round(at * 0.5));
    }
    return at;
}

fn stacked_steps(place: u32) -> f32 {
    return select(1.0, 0.0, (picture_places[1].y & (1u << (place - PICTURE_STACKED))) != 0u);
}

fn stacked_size(place: u32) -> vec2f {
    let layer = place - PICTURE_STACKED;
    let packed = picture_places[10u + layer / 4u][layer % 4u];
    return max(vec2f(vec2u(packed & 0xffffu, packed >> 16u)), vec2f(1.0));
}

fn stacked_level(place: u32, level: f32) -> f32 {
    let size = stacked_size(place);
    return (level + log2(f32(textureDimensions(picture_stack, 0).x) / max(size.x, size.y))) * stacked_steps(place);
}

fn stacked_grad(slot: u32, place: u32, uv: vec2f, step_x: vec2f, step_y: vec2f) -> vec4f {
    let mode = picture_mode(slot);
    let layer = place - PICTURE_STACKED;
    let dx = step_x * stacked_steps(place);
    let dy = step_y * stacked_steps(place);
    let way = mode % PICTURE_WAYS;
    let ways = vec2u(way % 3u, way / 3u);
    let at = vec2f(stacked_axis(uv.x, ways.x), stacked_axis(uv.y, ways.y));
    if mode >= PICTURE_WAYS {
        return textureSampleGrad(picture_stack, nearest_sampler, select(at, fract(at), ways == vec2u(0u)), layer, dx, dy);
    }
    if all(ways != vec2u(0u)) {
        return textureSampleGrad(picture_stack, clamp_sampler, at, layer, dx, dy);
    }
    let edge = 0.5 / vec2f(textureDimensions(picture_stack, 0));
    let inside = select(at, clamp(at, edge, vec2f(1.0) - edge), ways != vec2u(0u));
    return textureSampleGrad(picture_stack, repeat_sampler, inside, layer, dx, dy);
}

fn stacked_at(slot: u32, place: u32, uv: vec2f, level: f32) -> vec4f {
    let size = stacked_size(place);
    let step = exp2(level) / max(size.x, size.y);
    return stacked_grad(slot, place, uv, vec2f(step, 0.0), vec2f(0.0, step));
}

fn texture_shape(slot: u32) -> vec3f {
    let place = picture_place(slot);
#if !LACKS_0
    if place == 0u {
        return vec3f(vec2f(textureDimensions(picture_0, 0)), f32(textureNumLevels(picture_0)));
    }
#endif
#if !LACKS_1
    if place == 1u {
        return vec3f(vec2f(textureDimensions(picture_1, 0)), f32(textureNumLevels(picture_1)));
    }
#endif
#if !LACKS_2
    if place == 2u {
        return vec3f(vec2f(textureDimensions(picture_2, 0)), f32(textureNumLevels(picture_2)));
    }
#endif
#if !LACKS_3
    if place == 3u {
        return vec3f(vec2f(textureDimensions(picture_3, 0)), f32(textureNumLevels(picture_3)));
    }
#endif
#if !LACKS_4
    if place == 4u {
        return vec3f(vec2f(textureDimensions(picture_4, 0)), f32(textureNumLevels(picture_4)));
    }
#endif
    if place != PICTURE_NOWHERE {
        let size = stacked_size(place);
        return vec3f(size, select(1.0, floor(log2(max(size.x, size.y)) + 0.01) + 1.0, stacked_steps(place) > 0.0));
    }
    return vec3f(1.0);
}

#if !CLUSTERS
fn texture_color(slot: u32, uv: vec2f) -> vec4f {
    let place = picture_place(slot);
#if !LACKS_0
    if place == 0u {
        return textureSample(picture_0, picture_sampler_0, uv);
    }
#endif
#if !LACKS_1
    if place == 1u {
        return textureSample(picture_1, picture_sampler_1, uv);
    }
#endif
#if !LACKS_2
    if place == 2u {
        return textureSample(picture_2, picture_sampler_2, uv);
    }
#endif
#if !LACKS_3
    if place == 3u {
        return textureSample(picture_3, picture_sampler_3, uv);
    }
#endif
#if !LACKS_4
    if place == 4u {
        return textureSample(picture_4, picture_sampler_4, uv);
    }
#endif
    if place != PICTURE_NOWHERE {
        return stacked_grad(slot, place, uv, dpdx(uv), dpdy(uv));
    }
    return picture_blank(slot);
}
#endif

fn texture_color_at(slot: u32, uv: vec2f, level: f32) -> vec4f {
    let place = picture_place(slot);
#if !LACKS_0
    if place == 0u {
        return textureSampleLevel(picture_0, picture_sampler_0, uv, level);
    }
#endif
#if !LACKS_1
    if place == 1u {
        return textureSampleLevel(picture_1, picture_sampler_1, uv, level);
    }
#endif
#if !LACKS_2
    if place == 2u {
        return textureSampleLevel(picture_2, picture_sampler_2, uv, level);
    }
#endif
#if !LACKS_3
    if place == 3u {
        return textureSampleLevel(picture_3, picture_sampler_3, uv, level);
    }
#endif
#if !LACKS_4
    if place == 4u {
        return textureSampleLevel(picture_4, picture_sampler_4, uv, level);
    }
#endif
    if place != PICTURE_NOWHERE {
        return stacked_at(slot, place, uv, level);
    }
    return picture_blank(slot);
}

fn texture_color_grad(slot: u32, uv: vec2f, dx: vec2f, dy: vec2f) -> vec4f {
    let place = picture_place(slot);
#if !LACKS_0
    if place == 0u {
        return textureSampleGrad(picture_0, picture_sampler_0, uv, dx, dy);
    }
#endif
#if !LACKS_1
    if place == 1u {
        return textureSampleGrad(picture_1, picture_sampler_1, uv, dx, dy);
    }
#endif
#if !LACKS_2
    if place == 2u {
        return textureSampleGrad(picture_2, picture_sampler_2, uv, dx, dy);
    }
#endif
#if !LACKS_3
    if place == 3u {
        return textureSampleGrad(picture_3, picture_sampler_3, uv, dx, dy);
    }
#endif
#if !LACKS_4
    if place == 4u {
        return textureSampleGrad(picture_4, picture_sampler_4, uv, dx, dy);
    }
#endif
    if place != PICTURE_NOWHERE {
        return stacked_grad(slot, place, uv, dx, dy);
    }
    return picture_blank(slot);
}

fn texture_color_inside_at(slot: u32, uv: vec2f, level: f32) -> vec4f {
    let place = picture_place(slot);
#if !LACKS_0
    if place == 0u {
        return textureSampleLevel(picture_0, clamp_sampler, uv, level);
    }
#endif
#if !LACKS_1
    if place == 1u {
        return textureSampleLevel(picture_1, clamp_sampler, uv, level);
    }
#endif
#if !LACKS_2
    if place == 2u {
        return textureSampleLevel(picture_2, clamp_sampler, uv, level);
    }
#endif
#if !LACKS_3
    if place == 3u {
        return textureSampleLevel(picture_3, clamp_sampler, uv, level);
    }
#endif
#if !LACKS_4
    if place == 4u {
        return textureSampleLevel(picture_4, clamp_sampler, uv, level);
    }
#endif
    if place != PICTURE_NOWHERE {
        return textureSampleLevel(picture_stack, clamp_sampler, uv, place - PICTURE_STACKED, stacked_level(place, level));
    }
    return picture_blank(slot);
}

fn texture_color_inside_grad(slot: u32, uv: vec2f, dx: vec2f, dy: vec2f) -> vec4f {
    let place = picture_place(slot);
#if !LACKS_0
    if place == 0u {
        return textureSampleGrad(picture_0, clamp_sampler, uv, dx, dy);
    }
#endif
#if !LACKS_1
    if place == 1u {
        return textureSampleGrad(picture_1, clamp_sampler, uv, dx, dy);
    }
#endif
#if !LACKS_2
    if place == 2u {
        return textureSampleGrad(picture_2, clamp_sampler, uv, dx, dy);
    }
#endif
#if !LACKS_3
    if place == 3u {
        return textureSampleGrad(picture_3, clamp_sampler, uv, dx, dy);
    }
#endif
#if !LACKS_4
    if place == 4u {
        return textureSampleGrad(picture_4, clamp_sampler, uv, dx, dy);
    }
#endif
    if place != PICTURE_NOWHERE {
        return textureSampleGrad(picture_stack, clamp_sampler, uv, place - PICTURE_STACKED, dx * stacked_steps(place), dy * stacked_steps(place));
    }
    return picture_blank(slot);
}

fn texture_color_crisp(slot: u32, uv: vec2f) -> vec4f {
    let place = picture_place(slot);
#if !LACKS_0
    if place == 0u {
        return textureSampleLevel(picture_0, nearest_sampler, uv, 0.0);
    }
#endif
#if !LACKS_1
    if place == 1u {
        return textureSampleLevel(picture_1, nearest_sampler, uv, 0.0);
    }
#endif
#if !LACKS_2
    if place == 2u {
        return textureSampleLevel(picture_2, nearest_sampler, uv, 0.0);
    }
#endif
#if !LACKS_3
    if place == 3u {
        return textureSampleLevel(picture_3, nearest_sampler, uv, 0.0);
    }
#endif
#if !LACKS_4
    if place == 4u {
        return textureSampleLevel(picture_4, nearest_sampler, uv, 0.0);
    }
#endif
    if place != PICTURE_NOWHERE {
        return textureSampleLevel(picture_stack, nearest_sampler, uv, place - PICTURE_STACKED, 0.0);
    }
    return picture_blank(slot);
}
#else
@group(0) @binding(7) var textures: binding_array<texture_2d<f32>>;
@group(0) @binding(11) var samplers: binding_array<sampler>;

fn texture_shape(slot: u32) -> vec3f {
    return vec3f(vec2f(textureDimensions(textures[slot & PICTURE_SLOT], 0)), f32(textureNumLevels(textures[slot & PICTURE_SLOT])));
}

#if !CLUSTERS
fn texture_color(slot: u32, uv: vec2f) -> vec4f {
    return textureSample(textures[slot & PICTURE_SLOT], samplers[picture_mode(slot)], uv);
}
#endif

fn texture_color_at(slot: u32, uv: vec2f, level: f32) -> vec4f {
    return textureSampleLevel(textures[slot & PICTURE_SLOT], samplers[picture_mode(slot)], uv, level);
}

fn texture_color_grad(slot: u32, uv: vec2f, dx: vec2f, dy: vec2f) -> vec4f {
    return textureSampleGrad(textures[slot & PICTURE_SLOT], samplers[picture_mode(slot)], uv, dx, dy);
}

fn texture_color_inside_at(slot: u32, uv: vec2f, level: f32) -> vec4f {
    return textureSampleLevel(textures[slot & PICTURE_SLOT], clamp_sampler, uv, level);
}

fn texture_color_inside_grad(slot: u32, uv: vec2f, dx: vec2f, dy: vec2f) -> vec4f {
    return textureSampleGrad(textures[slot & PICTURE_SLOT], clamp_sampler, uv, dx, dy);
}

fn texture_color_crisp(slot: u32, uv: vec2f) -> vec4f {
    return textureSampleLevel(textures[slot & PICTURE_SLOT], nearest_sampler, uv, 0.0);
}
#endif

#if CLUSTERS
fn texture_color(slot: u32, uv: vec2f) -> vec4f {
    let dx = select(cluster_dx, dpdxFine(uv), cluster_even_x);
    let dy = select(cluster_dy, dpdyFine(uv), cluster_even_y);
    return texture_color_grad(slot, uv, dx, dy);
}
#endif

fn texture_size(slot: u32) -> vec2f {
    return texture_shape(slot).xy;
}

fn texture_color_texels(slot: u32, at: vec2f, low: vec2f, high: vec2f, reach: vec2f) -> vec4f {
    let wide = select(reach, 1.0 - reach, reach > vec2f(0.5));
    let place = at + select(vec2f(0.0), vec2f(0.015625), wide < vec2f(0.0001));
    let seam = floor(place + 0.5);
    let share = clamp((place - seam) / max(wide, vec2f(0.0001)) + 0.5, vec2f(0.0), vec2f(1.0));
    let size = texture_size(slot);
    let first = (clamp(seam - 1.0, low, max(high - 1.0, low)) + 0.5) / size;
    let last = (clamp(seam, low, max(high - 1.0, low)) + 0.5) / size;
    if all(share * (1.0 - share) < vec2f(0.002)) {
        return texture_color_crisp(slot, select(first, last, share > vec2f(0.5)));
    }
    let a = texture_color_crisp(slot, first);
    let b = texture_color_crisp(slot, vec2f(last.x, first.y));
    let c = texture_color_crisp(slot, vec2f(first.x, last.y));
    let d = texture_color_crisp(slot, last);
    let parts = vec4f(1.0 - share.x, share.x, 1.0 - share.x, share.x) * vec4f(1.0 - share.yy, share.yy);
    let inks = parts * vec4f(a.a, b.a, c.a, d.a);
    let ink = inks.x + inks.y + inks.z + inks.w;
    return vec4f((a.rgb * inks.x + b.rgb * inks.y + c.rgb * inks.z + d.rgb * inks.w) / max(ink, 0.0001), ink);
}

fn texture_color_inside(slot: u32, uv: vec2f) -> vec4f {
    return texture_color_inside_grad(slot, uv, dpdx(uv), dpdy(uv));
}

fn picture_level_size(size: vec2f, level: f32) -> vec2f {
    return max(floor(size / exp2(level)), vec2f(1.0));
}

fn picture_part_level(slot: u32, uv: vec2f, part: vec4f, size: vec2f, level: f32) -> vec4f {
    let there = picture_level_size(size, level);
    let low = ceil(part.xy * there - 0.01) + 0.5;
    let high = floor(part.zw * there + 0.01) - 0.5;
    let inside = select((low + high) * 0.5, clamp(uv * there, low, high), low <= high);
    return texture_color_inside_at(slot, inside / there, level);
}

fn texture_color_part(slot: u32, uv: vec2f, part: vec4f, dx: vec2f, dy: vec2f) -> vec4f {
    if all(part.xy <= vec2f(0.0)) && all(part.zw >= vec2f(1.0)) {
        return texture_color_inside_grad(slot, uv, dx, dy);
    }
    let shape = texture_shape(slot);
    let size = shape.xy;
    let across = dx * size;
    let down = dy * size;
    let wanted = 0.5 * log2(max(max(dot(across, across), dot(down, down)), 1.0));
    let extent = (part.zw - part.xy) * size;
    var last = floor(log2(max(min(extent.x, extent.y), 1.0) + 0.01));
    let there = picture_level_size(size, last);
    if any(floor(part.zw * there + 0.01) - ceil(part.xy * there - 0.01) < vec2f(1.0)) {
        last = max(last - 1.0, 0.0);
    }
    let level = min(wanted, min(last, shape.z - 1.0));
    let near = picture_part_level(slot, uv, part, size, floor(level));
    if fract(level) == 0.0 {
        return near;
    }
    return mix(near, picture_part_level(slot, uv, part, size, floor(level) + 1.0), fract(level));
}
