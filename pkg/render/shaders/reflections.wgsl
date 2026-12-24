#import bitey::screen
#import bitey::effect
#import bitey::packed_normal

struct ReflectionRow {
    last_from_now: mat4x4f,
    strength: f32,
    roughest: f32,
    thickness: f32,
    reach: f32,
    steps: u32,
    edge: f32,
    levels: f32,
    shift: f32,
}

@group(0) @binding(1) var<uniform> reflection: ReflectionRow;
@group(0) @binding(2) var reflection_depth: texture_depth_2d;
@group(0) @binding(3) var reflection_normals: texture_2d<f32>;
@group(0) @binding(4) var reflection_motion: texture_2d<f32>;
@group(0) @binding(5) var reflection_seen: texture_2d<f32>;
@group(0) @binding(6) var reflection_sampler: sampler;

fn reflection_away(depth: f32) -> f32 {
    if (effect.flags & EFFECT_ORTHOGRAPHIC) != 0u {
        return (effect.view_to_clip[3].z - depth) / effect.view_to_clip[2].z;
    }
    return effect.near / max(depth, 0.0000001);
}

fn reflection_ndc(point: vec3f) -> vec3f {
    let clip = effect.world_to_clip * vec4f(point, 1.0);
    return clip.xyz / clip.w;
}

fn reflection_scene(ndc: vec2f) -> f32 {
    let uv = vec2f(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);
    let last = vec2i(effect.size) - 1;
    return textureLoad(reflection_depth, clamp(vec2i(uv * effect.size), vec2i(0), last), 0);
}

fn reflection_past(uv: vec2f, at: vec2i, depth: f32) -> vec2f {
    let moved = textureLoad(reflection_motion, at, 0).xy;
    if all(abs(moved) < vec2f(4.0)) {
        return uv - moved;
    }
    let last = reflection.last_from_now * vec4f(effect_ndc(uv), depth, 1.0);
    let spot = last.xy / max(last.w, 0.000001);
    return vec2f(spot.x * 0.5 + 0.5, 0.5 - spot.y * 0.5);
}

@fragment
fn reflection_fragment(in: ScreenOut) -> @location(0) vec4f {
    let pixel = vec2i(in.position.xy);
    let depth = textureLoad(reflection_depth, pixel, 0);
    if depth <= 0.0 {
        return vec4f(0.0, 0.0, 0.0, -1.0);
    }
    let packed = textureLoad(reflection_normals, pixel, 0);
    let rough = packed_roughness(packed);
    if rough >= reflection.roughest {
        return vec4f(0.0, 0.0, 0.0, -1.0);
    }
    let normal = packed_normal(packed);
    let slope = floor(normal.y * 3.99 + 4.0);
    let missed = vec4f(0.0, 0.0, 0.0, slope);
    let here = effect_world(in.uv, depth);
    let away = max(abs(reflection_away(depth)), 0.0001);
    let toward = effect_direction(in.uv);
    let way = reflect(toward, normal);
    let start = here + normal * (away * 0.002 + 0.0005);

    let ahead = -(effect.world_to_view * vec4f(way, 0.0)).z;
    var reach = reflection.reach;
    if (effect.flags & EFFECT_ORTHOGRAPHIC) == 0u && ahead < 0.0 {
        reach = min(reach, (away - effect.near * 1.01) / -ahead);
    }
    if reach <= 0.0 {
        return missed;
    }
    let first = reflection_ndc(start);
    let final_ = reflection_ndc(start + way * reach);
    let run = final_ - first;
    let bounds = (select(vec2f(-1.0), vec2f(1.0), run.xy > vec2f(0.0)) - first.xy) / select(run.xy, vec2f(0.000001), abs(run.xy) < vec2f(0.000001));
    let share = saturate(min(abs(bounds.x), abs(bounds.y)));
    let path = run * share;
    let pixels = length(path.xy * 0.5 * effect.size);
    if pixels < 1.0 {
        return missed;
    }

    let count = min(f32(reflection.steps), ceil(pixels));
    let noise = fract(pixel_noise(in.position.xy) + reflection.shift);
    var before = 0.0;
    var found = -1.0;
    for (var k = 0u; k < u32(count); k += 1u) {
        let part = (f32(k) + 0.25 + noise * 0.75) / count;
        let t = part * mix(part, 1.0, min(1.0, count / pixels));
        let spot = first + path * t;
        let wall = reflection_scene(spot.xy);
        if wall > spot.z {
            let ray = reflection_away(spot.z);
            let seen = reflection_away(wall);
            let entered = reflection_away(first.z + path.z * before);
            let deep = max(reflection.thickness * (1.0 + seen * 0.02), abs(ray - entered) * 1.2);
            if wall > 0.0 && ray - seen < deep {
                found = t;
                break;
            }
        }
        before = t;
    }
    if found < 0.0 {
        return missed;
    }
    var low = before;
    var high = found;
    for (var k = 0u; k < 6u; k += 1u) {
        let middle = (low + high) * 0.5;
        let spot = first + path * middle;
        if reflection_scene(spot.xy) > spot.z {
            high = middle;
        } else {
            low = middle;
        }
    }
    let hit = first + path * high;
    let uv = vec2f(hit.x * 0.5 + 0.5, 0.5 - hit.y * 0.5);
    let at = clamp(vec2i(uv * effect.size), vec2i(0), vec2i(effect.size) - 1);
    let facing = dot(packed_normal(textureLoad(reflection_normals, at, 0)), way);
    let gap = reflection_away(hit.z) - reflection_away(textureLoad(reflection_depth, at, 0));
    if facing > 0.1 || gap > reflection.thickness * (1.0 + away * 0.02) * 2.0 {
        return missed;
    }
    let past = reflection_past(uv, at, hit.z);
    let border = min(min(past.x, past.y), min(1.0 - past.x, 1.0 - past.y));
    let ring = min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y));
    var sure = smoothstep(0.0, max(reflection.edge, 0.001), min(border, ring));
    sure *= 1.0 - smoothstep(reflection.roughest * 0.6, reflection.roughest, rough);
    sure *= 1.0 - smoothstep(0.8, 1.0, high * share);
    let crossed = length((hit.xy - first.xy) * 0.5 * effect.size);
    let level = clamp(log2(max(crossed * rough * rough * 1.5, 1.0)), 0.0, reflection.levels - 1.0);
    let color = effect_finite(textureSampleLevel(reflection_seen, reflection_sampler, past, level).rgb) * (effect_stored() / effect_stored_before());
    return vec4f(min(color, vec3f(64000.0)), slope + 0.99 * saturate(sure * reflection.strength));
}
