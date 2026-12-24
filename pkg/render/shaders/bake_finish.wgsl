struct FinishJob {
    width: u32,
    height: u32,
    deep: u32,
    step: u32,
    reach: i32,
    edge: f32,
    spare_a: u32,
    spare_b: u32,
}

struct FinishPoint {
    position: vec3f,
    normal: u32,
    face: u32,
    size: f32,
    at: u32,
    spare: u32,
}

@group(0) @binding(0) var<uniform> finish: FinishJob;
@group(0) @binding(1) var<storage, read> finish_points: array<FinishPoint>;
@group(0) @binding(2) var<storage, read> finish_cells: array<u32>;
@group(0) @binding(3) var<storage, read> finish_sums: array<vec4f>;
@group(0) @binding(4) var<storage, read> finish_from: array<vec4f>;
@group(0) @binding(5) var<storage, read_write> finish_to: array<vec4f>;
@group(0) @binding(6) var<storage, read_write> finish_words: array<vec2u>;

fn finish_normal(word: u32) -> vec3f {
    let e = unpack2x16snorm(word);
    let z = 1.0 - abs(e.x) - abs(e.y);
    let fold = max(-z, 0.0);
    return normalize(vec3f(e.x + select(fold, -fold, e.x >= 0.0), e.y + select(fold, -fold, e.y >= 0.0), z));
}

fn finish_brightness(color: vec3f) -> f32 {
    return dot(color, vec3f(0.2126, 0.7152, 0.0722));
}

fn finish_packed(color: vec3f) -> vec2u {
    let safe = clamp(color, vec3f(0.0), vec3f(65000.0));
    return vec2u(pack2x16float(safe.rg), pack2x16float(vec2f(safe.b, 1.0)));
}

@compute @workgroup_size(64)
fn finish_mean(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= finish.width {
        return;
    }
    let sum = finish_sums[id.x * 2u];
    let behind = finish_sums[id.x * 2u + 1u].x;
    let good = sum.w > 0.0 && behind < sum.w * 0.4;
    finish_to[id.x] = vec4f(sum.rgb / max(sum.w, 1.0), select(0.0, 1.0, good));
}

@compute @workgroup_size(8, 8)
fn finish_smooth(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= finish.width || id.y >= finish.height {
        return;
    }
    let cell = finish_cells[id.y * finish.width + id.x];
    if cell == 0u {
        return;
    }
    let own = finish_points[cell - 1u];
    let mine = finish_from[cell - 1u];
    let normal = finish_normal(own.normal);
    let bright = finish_brightness(mine.rgb);
    let wide = own.size * f32(finish.step) * 1.6;
    var sum = vec4f(0.0);
    for (var y = -2; y <= 2; y += 1) {
        for (var x = -2; x <= 2; x += 1) {
            let at = vec2i(id.xy) + vec2i(x, y) * i32(finish.step);
            if at.x < 0 || at.y < 0 || at.x >= i32(finish.width) || at.y >= i32(finish.height) {
                continue;
            }
            let other = finish_cells[u32(at.y) * finish.width + u32(at.x)];
            if other == 0u {
                continue;
            }
            let theirs = finish_points[other - 1u];
            let seen = finish_from[other - 1u];
            let apart = theirs.position - own.position;
            let turned = saturate(dot(normal, finish_normal(theirs.normal)));
            let off = abs(dot(apart, normal)) / max(own.size, 0.000001);
            var weight = seen.a * exp(-dot(apart, apart) / (wide * wide)) * pow(turned, 32.0) * exp(-off * off);
            if mine.a > 0.0 {
                let change = abs(finish_brightness(seen.rgb) - bright) / max(bright + finish_brightness(seen.rgb), 0.0001);
                weight *= exp(-change * change / (finish.edge * finish.edge));
            }
            sum += vec4f(seen.rgb, 1.0) * weight;
        }
    }
    finish_to[cell - 1u] = select(mine, vec4f(sum.rgb / max(sum.w, 1.0e-20), 1.0), sum.w > 1.0e-12);
}

fn finish_whole(cell: u32) -> vec3f {
    return finish_from[cell].rgb + finish_sums[cell * 2u + 1u].yzw / max(finish_sums[cell * 2u].w, 1.0);
}

@compute @workgroup_size(8, 8)
fn finish_map(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= finish.width || id.y >= finish.height {
        return;
    }
    let to = id.y * finish.width + id.x;
    let cell = finish_cells[to];
    if cell != 0u && finish_from[cell - 1u].a > 0.0 {
        finish_words[to] = finish_packed(finish_whole(cell - 1u));
        return;
    }
    var sum = vec4f(0.0);
    for (var reach = 1; reach <= finish.reach && sum.w <= 0.0; reach += 1) {
        for (var y = -reach; y <= reach; y += 1) {
            for (var x = -reach; x <= reach; x += 1) {
                let at = vec2i(id.xy) + vec2i(x, y);
                if max(abs(x), abs(y)) != reach || at.x < 0 || at.y < 0 || at.x >= i32(finish.width) || at.y >= i32(finish.height) {
                    continue;
                }
                let other = finish_cells[u32(at.y) * finish.width + u32(at.x)];
                if other == 0u {
                    continue;
                }
                sum += vec4f(finish_whole(other - 1u), 1.0) * (finish_from[other - 1u].a / f32(x * x + y * y));
            }
        }
    }
    finish_words[to] = finish_packed(sum.rgb / max(sum.w, 0.000001));
}

fn finish_side(cell: u32, side: u32) -> vec4f {
    let count = finish_sums[cell * 7u + 6u];
    let good = count.y > 0.0 && count.x < count.y * 0.25;
    return vec4f(finish_sums[cell * 7u + side].rgb / max(count.y, 1.0), select(0.0, 1.0, good));
}

@compute @workgroup_size(4, 4, 4)
fn finish_volume(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= finish.width || id.y >= finish.height || id.z >= finish.deep {
        return;
    }
    let size = vec3i(vec3u(finish.width, finish.height, finish.deep));
    let layer = finish.width * finish.height;
    let cell = id.z * layer + id.y * finish.width + id.x;
    for (var side = 0u; side < 6u; side += 1u) {
        let own = finish_side(cell, side);
        var sum = vec4f(own.rgb, 1.0) * own.a;
        for (var reach = 1; reach <= finish.reach && sum.w <= 0.0; reach += 1) {
            for (var z = -reach; z <= reach; z += 1) {
                for (var y = -reach; y <= reach; y += 1) {
                    for (var x = -reach; x <= reach; x += 1) {
                        let at = vec3i(id) + vec3i(x, y, z);
                        if max(abs(x), max(abs(y), abs(z))) != reach || any(at < vec3i(0)) || any(at >= size) {
                            continue;
                        }
                        let seen = finish_side(u32(at.z) * layer + u32(at.y) * finish.width + u32(at.x), side);
                        sum += vec4f(seen.rgb, 1.0) * (seen.a / f32(x * x + y * y + z * z));
                    }
                }
            }
        }
        if sum.w <= 0.0 {
            sum = vec4f(own.rgb, 1.0);
        }
        finish_words[(side * finish.deep + id.z) * layer + id.y * finish.width + id.x] = finish_packed(sum.rgb / sum.w);
    }
}

@compute @workgroup_size(64)
fn finish_probe(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= finish.width {
        return;
    }
    let sum = finish_sums[id.x * 2u];
    finish_words[id.x] = finish_packed(sum.rgb / max(sum.w, 1.0));
}
