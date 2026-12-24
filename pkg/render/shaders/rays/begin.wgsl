#import bitey::rays::goals

const FIRST_TRIES: u32 = 12u;
const LAMP_MEMORY: f32 = 20.0;
const BOUNCE_MEMORY: f32 = 12.0;

fn first_lamp(p: Pixel) -> Lamp {
    var out = Lamp(LAMP_NONE, 0u, 0.0, 0.0);
    if !has(RAYS_DIRECT) || lamp_count() == 0u {
        return out;
    }
    var sum = 0.0;
    var goal = 0.0;
    for (var k = 0u; k < FIRST_TRIES; k += 1u) {
        let index = lamp_pick(luck_next(), luck_next());
        let seed = luck_word();
        let seen = lamp_seen(index, seed, p.position);
        let value = lamp_goal(p, seen);
        let weight = value / max(lamp_chance(index) * seen.share, 1.0e-12);
        sum += weight;
        if weight > 0.0 && luck_next() * sum < weight {
            out.index = index;
            out.seed = seed;
            goal = value;
        }
    }
    out.count = 1.0;
    if goal > 0.0 {
        out.weight = sum / (goal * f32(FIRST_TRIES));
        if all(lamp_clear(p.position, p.normal, lamp_seen(out.index, out.seed, p.position)) <= vec3f(0.0)) {
            out.weight = 0.0;
        }
    }
    return out;
}

fn first_bounce(p: Pixel) -> Bounce {
    var out: Bounce;
    if !has(RAYS_BOUNCE) {
        return out;
    }
    let toward = around_normal(p.normal, luck_pair());
    let hit = trace_ray(ray_start(p.position, p.normal), toward, ray.most);
    if hit.found {
        let s = hit_surface(hit, toward);
        out.position = s.position;
        out.normal = s.face_normal;
        out.light = held_back(light_from_hit(s));
    } else {
        out.position = p.position + toward * 10000.0;
        out.normal = -toward;
        out.light = held_back(sky_soft(toward));
    }
    out.count = 1.0;
    out.weight = 3.14159265358979 / max(dot(p.normal, toward), 0.0001);
    return out;
}

fn last_kept(p: Pixel, pixel: vec2u) -> Kept {
    var out: Kept;
    if has(RAYS_FRESH) {
        return out;
    }
    let spot = last_spot(pixel, p.position);
    let away = distance(p.position, ray.last_eye);
    for (var k = 0u; k < 4u; k += 1u) {
        let shift = select(vec2f(0.0), (luck_pair() - 0.5) * 6.0, k > 0u);
        let at = vec2i(floor(spot + shift));
        if !inside_picture(at) {
            continue;
        }
        let kept = held_at(vec2u(at), false);
        if kept.depth <= 0.0 || abs(kept.depth - away) > away * 0.05 + 0.02 || dot(kept.normal, p.normal) < 0.85 {
            continue;
        }
        return kept;
    }
    return out;
}

fn merged_lamp(p: Pixel, now: Lamp, last: Lamp) -> Lamp {
    if last.count <= 0.0 {
        return now;
    }
    var out = now;
    let old = min(last.count, LAMP_MEMORY);
    var goal = 0.0;
    var sum = 0.0;
    if now.index != LAMP_NONE {
        goal = lamp_goal(p, lamp_seen(now.index, now.seed, p.position));
        sum = goal * now.weight * now.count;
    }
    if last.index != LAMP_NONE {
        let value = lamp_goal(p, lamp_seen(last.index, last.seed, p.position));
        let weight = value * last.weight * old;
        sum += weight;
        if weight > 0.0 && luck_next() * sum < weight {
            out.index = last.index;
            out.seed = last.seed;
            goal = value;
        }
    }
    out.count = now.count + old;
    out.weight = select(0.0, sum / (goal * out.count), goal > 0.0);
    return out;
}

fn merged_bounce(p: Pixel, now: Bounce, last: Bounce) -> Bounce {
    if last.count <= 0.0 {
        return now;
    }
    var out = now;
    let old = min(last.count, BOUNCE_MEMORY);
    var goal = bounce_goal(p, now);
    var sum = goal * now.weight * now.count;
    let value = bounce_goal(p, last);
    let weight = value * last.weight * old;
    sum += weight;
    if weight > 0.0 && luck_next() * sum < weight {
        out = last;
        goal = value;
    }
    out.count = now.count + old;
    out.weight = select(0.0, sum / (goal * out.count), goal > 0.0);
    return out;
}

@compute @workgroup_size(8, 8)
fn begin_compute(@builtin(global_invocation_id) id: vec3u) {
    if any(id.xy >= ray.size) {
        return;
    }
    luck_begin(id.xy, ray.frame, 2u);
    ray_luck = luck_next();
    let p = pixel_at(id.xy);
    var kept: Kept;
    kept.lamp.index = LAMP_NONE;
    if p.there {
        let last = last_kept(p, id.xy);
        kept.lamp = first_lamp(p);
        kept.bounce = first_bounce(p);
        if has(RAYS_DIRECT) {
            kept.lamp = merged_lamp(p, kept.lamp, last.lamp);
        }
        if has(RAYS_BOUNCE) {
            kept.bounce = merged_bounce(p, kept.bounce, last.bounce);
        }
        kept.depth = distance(p.position, view.eye);
        kept.normal = p.normal;
    }
    keep(id.xy, true, kept);
}
