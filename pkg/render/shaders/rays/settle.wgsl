#import bitey::rays::pixel

@group(2) @binding(4) var diffuse_now: texture_2d<f32>;
@group(2) @binding(5) var shine_now: texture_2d<f32>;
@group(2) @binding(6) var diffuse_last: texture_2d<f32>;
@group(2) @binding(7) var shine_last: texture_2d<f32>;
@group(2) @binding(8) var ages_last: texture_2d<f32>;
@group(2) @binding(9) var diffuse_out: texture_storage_2d<rgba16float, write>;
@group(2) @binding(10) var shine_out: texture_storage_2d<rgba16float, write>;
@group(2) @binding(11) var ages_out: texture_storage_2d<rgba32float, write>;

struct Past {
    diffuse: vec4f,
    shine: vec4f,
    ages: vec2f,
    found: f32,
}

fn normal_number(n: vec3f) -> f32 {
    let p = vec2f(unpack2x16snorm(octahedral_word(n))) * 0.5 + 0.5;
    let q = floor(p * 4095.0 + 0.5);
    return q.x * 4096.0 + q.y;
}

fn normal_of(number: f32) -> vec3f {
    let x = floor(number / 4096.0);
    return octahedral(vec2f(x, number - x * 4096.0) / 4095.0 * 2.0 - 1.0);
}

fn past_at(spot: vec2f, away: f32, normal: vec3f, strict: f32) -> Past {
    var out: Past;
    if has(RAYS_FRESH) {
        return out;
    }
    let base = floor(spot - 0.5);
    let part = spot - 0.5 - base;
    for (var k = 0u; k < 4u; k += 1u) {
        let corner = vec2f(f32(k & 1u), f32(k >> 1u));
        let at = vec2i(base + corner);
        if any(at < vec2i(0)) || any(at >= vec2i(ray.size)) {
            continue;
        }
        let ages = textureLoad(ages_last, at, 0);
        if ages.z <= 0.0 || abs(ages.z - away) > away * 0.05 + 0.02 || dot(normal_of(ages.w), normal) < strict {
            continue;
        }
        let share = max(mix(1.0 - part.x, part.x, corner.x) * mix(1.0 - part.y, part.y, corner.y), 0.0001);
        out.diffuse += textureLoad(diffuse_last, at, 0) * share;
        out.shine += textureLoad(shine_last, at, 0) * share;
        out.ages += ages.xy * share;
        out.found += share;
    }
    if out.found > 0.01 {
        let changed = stored_exposure() / stored_before();
        out.diffuse *= vec4f(vec3f(changed), changed * changed) / out.found;
        out.shine *= vec4f(vec3f(changed), changed * changed) / out.found;
        out.ages /= out.found;
    } else {
        out.found = 0.0;
        out.ages = vec2f(0.0);
    }
    return out;
}

@compute @workgroup_size(8, 8)
fn settle_compute(@builtin(global_invocation_id) id: vec3u) {
    if any(id.xy >= ray.size) {
        return;
    }
    let p = pixel_at(id.xy);
    if !p.there {
        textureStore(diffuse_out, id.xy, vec4f(0.0));
        textureStore(shine_out, id.xy, vec4f(0.0));
        textureStore(ages_out, id.xy, vec4f(0.0));
        return;
    }
    let diffuse = textureLoad(diffuse_now, id.xy, 0).rgb;
    let shine = textureLoad(shine_now, id.xy, 0);
    let away = distance(p.position, view.eye);
    let old_away = distance(p.position, ray.last_eye);
    let spot = last_spot(id.xy, p.position);
    let past = past_at(spot, old_away, p.normal, 0.85);
    var mirrored = past;
    let clear = p.roughness < 0.3 && shine.a > 0.0;
    if clear {
        let ghost = p.position - p.eye * shine.a;
        let found = past_at(last_place(ghost), old_away, p.normal, 0.95);
        if found.found > 0.0 {
            mirrored = found;
        }
    }
    var mean = vec3f(0.0);
    var squares = vec3f(0.0);
    var count = 0.0;
    for (var y = -1; y <= 1; y += 1) {
        for (var x = -1; x <= 1; x += 1) {
            let at = vec2i(id.xy) + vec2i(x, y);
            if any(at < vec2i(0)) || any(at >= vec2i(ray.size)) {
                continue;
            }
            let c = textureLoad(shine_now, at, 0).rgb;
            mean += c;
            squares += c * c;
            count += 1.0;
        }
    }
    mean /= count;
    let spread = sqrt(max(squares / count - mean * mean, vec3f(0.0)));
    let room = select(3.0, 1.5, clear) * spread + 0.01;
    let shine_known = clamp(mirrored.shine.rgb, mean - room, mean + room);

    let most = max(ray.history, 1.0);
    let diffuse_age = min(past.ages.x + 1.0, most);
    let shine_age = min(mirrored.ages.y + 1.0, select(most, most * 0.5, clear));
    let a = luminance_of(diffuse);
    let b = luminance_of(shine.rgb);
    let d = mix(past.diffuse, vec4f(diffuse, a * a), 1.0 / diffuse_age);
    let s = mix(vec4f(shine_known, mirrored.shine.a), vec4f(shine.rgb, b * b), 1.0 / shine_age);
    textureStore(diffuse_out, id.xy, min(d, vec4f(60000.0)));
    textureStore(shine_out, id.xy, min(s, vec4f(60000.0)));
    textureStore(ages_out, id.xy, vec4f(diffuse_age, shine_age, away, normal_number(p.normal)));
}
