#import bitey::frustum
#import bitey::visible

struct CullView {
    world_to_view: mat4x4f,
    view_to_clip: mat4x4f,
    planes: array<vec4f, 6>,
    levels: array<vec4u, 16>,
    size: vec2f,
    first_item: u32,
    items: u32,
    first_draw: u32,
    draws: u32,
    level_count: u32,
    bit: u32,
    smallest: f32,
    spare_a: f32,
    spare_b: f32,
    spare_c: f32,
}

struct DrawArguments {
    indices: u32,
    hides: u32,
    first_index: u32,
    base_vertex: i32,
    first_instance: u32,
}

struct DrawCounter {
    indices: u32,
    instances: atomic<u32>,
    first_index: u32,
    base_vertex: i32,
    first_instance: u32,
}

@group(0) @binding(0) var<uniform> cull_view: CullView;
@group(0) @binding(1) var<storage, read> bounds: array<vec4f>;
@group(0) @binding(2) var<storage, read> listed: array<u32>;
@group(0) @binding(3) var<storage, read> ranges: array<DrawArguments>;
@group(0) @binding(4) var<storage, read_write> counters: array<DrawCounter>;
@group(0) @binding(5) var<storage, read_write> kept: array<u32>;
@group(0) @binding(6) var<storage, read_write> seen: array<u32>;
@group(0) @binding(7) var<storage, read> pyramid: array<f32>;

fn draw_of(item: u32) -> u32 {
    var low = cull_view.first_draw;
    var high = cull_view.first_draw + cull_view.draws;
    while high - low > 1u {
        let middle = (low + high) / 2u;
        if ranges[middle].first_instance <= item {
            low = middle;
        } else {
            high = middle;
        }
    }
    return low;
}

fn in_frustum(sphere: vec4f) -> bool {
    for (var i = 0u; i < 6u; i++) {
        if sphere_outside(cull_view.planes[i], sphere) {
            return false;
        }
    }
    return true;
}

fn covers_enough(sphere: vec4f) -> bool {
    let center = cull_view.world_to_view * vec4f(sphere.xyz, 1.0);
    let w = cull_view.view_to_clip[2].w * center.z + cull_view.view_to_clip[3].w;
    if w <= sphere.w {
        return true;
    }
    return sphere.w * cull_view.view_to_clip[1].y >= cull_view.smallest * w;
}

fn is_hidden(sphere: vec4f) -> bool {
    if cull_view.level_count == 0u {
        return false;
    }
    let center = (cull_view.world_to_view * vec4f(sphere.xyz, 1.0)).xyz;
    let box = box_on_screen(center, sphere.w, cull_view.view_to_clip);
    if box.crosses {
        return false;
    }
    let first = box_first(box, cull_view.size);
    let last = box_last(box, cull_view.size);
    let span = max(last.x - first.x, last.y - first.y);
    var level = 0u;
    if span > 1u {
        level = firstLeadingBit(span);
    }
    loop {
        let shift = vec2u(level);
        let reach = (last >> shift) - (first >> shift);
        if max(reach.x, reach.y) <= 1u || level + 1u >= cull_view.level_count {
            break;
        }
        level++;
    }
    level = min(level, cull_view.level_count - 1u);
    let row = cull_view.levels[level];
    let corner = row.yz - 1u;
    let a = min(first >> vec2u(level), corner);
    let b = min(last >> vec2u(level), corner);
    let top = min(pyramid[row.x + a.y * row.y + a.x], pyramid[row.x + a.y * row.y + b.x]);
    let bottom = min(pyramid[row.x + b.y * row.y + a.x], pyramid[row.x + b.y * row.y + b.x]);
    return box_behind(box, min(top, bottom));
}

fn keep(draw: u32, word: u32) {
    let place = atomicAdd(&counters[draw].instances, 1u);
    kept[ranges[draw].first_instance + place] = word;
}

@compute @workgroup_size(64)
fn reset(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= cull_view.draws {
        return;
    }
    let draw = cull_view.first_draw + id.x;
    let source = ranges[draw];
    counters[draw].indices = source.indices;
    atomicStore(&counters[draw].instances, 0u);
    counters[draw].first_index = source.first_index;
    counters[draw].base_vertex = source.base_vertex;
    counters[draw].first_instance = source.first_instance;
}

@compute @workgroup_size(64)
fn occluders(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= cull_view.items {
        return;
    }
    let item = cull_view.first_item + id.x;
    let word = listed[item];
    let instance = word & VISIBLE_INDEX;
    if (seen[instance] & cull_view.bit) == 0u {
        return;
    }
    let sphere = bounds[instance];
    if sphere.w >= 0.0 && !(in_frustum(sphere) && covers_enough(sphere)) {
        return;
    }
    keep(draw_of(item), word);
}

@compute @workgroup_size(64)
fn visible(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= cull_view.items {
        return;
    }
    let item = cull_view.first_item + id.x;
    let word = listed[item];
    let instance = word & VISIBLE_INDEX;
    let sphere = bounds[instance];
    let draw = draw_of(item);
    let shown = sphere.w < 0.0 || (in_frustum(sphere) && (ranges[draw].hides == 0u || !is_hidden(sphere)));
    if cull_view.bit != 0u {
        let others = seen[instance] & ~cull_view.bit;
        seen[instance] = others | select(0u, cull_view.bit, shown);
    }
    if shown {
        keep(draw, word);
    }
}
