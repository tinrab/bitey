#import bitey::rays::mirror

@group(2) @binding(8) var diffuse_out: texture_storage_2d<rgba16float, write>;
@group(2) @binding(9) var shine_out: texture_storage_2d<rgba16float, write>;

const NEIGHBORS: u32 = 4u;
const REACH: f32 = 30.0;

struct Light {
    diffuse: vec3f,
    shine: vec3f,
    away: f32,
}

fn stretch(p: Pixel, other: vec3f, b: Bounce) -> f32 {
    let mine = b.position - p.position;
    let theirs = b.position - other;
    let near = dot(mine, mine);
    let far = dot(theirs, theirs);
    let a = abs(dot(b.normal, mine)) / max(sqrt(near), 0.0001);
    let c = abs(dot(b.normal, theirs)) / max(sqrt(far), 0.0001);
    let out = a / max(c, 0.0001) * far / max(near, 0.0001);
    return select(out, 0.0, out > 10.0 || out < 0.1);
}

fn share_all(p: Pixel, pixel: vec2u, own: Kept) -> Kept {
    var out = own;
    var lamp_value = 0.0;
    if own.lamp.index != LAMP_NONE {
        lamp_value = lamp_goal(p, lamp_seen(own.lamp.index, own.lamp.seed, p.position));
    }
    var lamp_sum = lamp_value * own.lamp.weight * own.lamp.count;
    var lamp_count_sum = own.lamp.count;
    var bounce_value = bounce_goal(p, own.bounce);
    var bounce_sum = bounce_value * own.bounce.weight * own.bounce.count;
    var bounce_count_sum = own.bounce.count;
    let young = own.lamp.count + own.bounce.count < 8.0;
    let turns = select(NEIGHBORS, NEIGHBORS * 2u, young);
    for (var k = 0u; k < turns; k += 1u) {
        let shift = around_disk(luck_pair()) * REACH;
        let at = vec2i(vec2f(pixel) + 0.5 + shift);
        if !inside_picture(at) || all(at == vec2i(pixel)) {
            continue;
        }
        let other = held_at(vec2u(at), true);
        if other.depth <= 0.0 || abs(other.depth - out.depth) > out.depth * 0.1 || dot(other.normal, p.normal) < 0.9 {
            continue;
        }
        if other.lamp.index != LAMP_NONE && has(RAYS_DIRECT) {
            let value = lamp_goal(p, lamp_seen(other.lamp.index, other.lamp.seed, p.position));
            let weight = value * other.lamp.weight * other.lamp.count;
            lamp_sum += weight;
            lamp_count_sum += other.lamp.count;
            if weight > 0.0 && luck_next() * lamp_sum < weight {
                out.lamp = other.lamp;
                lamp_value = value;
            }
        }
        if other.bounce.count > 0.0 && has(RAYS_BOUNCE) {
            let there = pixel_at(vec2u(at));
            let value = bounce_goal(p, other.bounce) * stretch(p, there.position, other.bounce);
            let weight = value * other.bounce.weight * other.bounce.count;
            bounce_sum += weight;
            bounce_count_sum += other.bounce.count;
            if weight > 0.0 && luck_next() * bounce_sum < weight {
                out.bounce = other.bounce;
                bounce_value = bounce_goal(p, other.bounce);
            }
        }
    }
    out.lamp.weight = select(0.0, lamp_sum / (lamp_value * lamp_count_sum), lamp_value > 0.0);
    out.lamp.count = lamp_count_sum;
    out.bounce.weight = select(0.0, bounce_sum / (bounce_value * bounce_count_sum), bounce_value > 0.0);
    out.bounce.count = bounce_count_sum;
    return out;
}

fn lamp_light(p: Pixel, lamp: Lamp) -> Light {
    var out: Light;
    if lamp.index == LAMP_NONE || lamp.weight <= 0.0 {
        return out;
    }
    let seen = lamp_seen(lamp.index, lamp.seed, p.position);
    if dot(p.normal, seen.toward) <= 0.0 {
        return out;
    }
    let light = seen.light * lamp_clear(p.position, p.normal, seen) * lamp.weight;
    out.diffuse = light * max(dot(p.normal, seen.toward), 0.0) * 0.318309886;
    if !(seen.glow && has(RAYS_MIRROR) && p.roughness < SHARP) {
        out.shine = light * shine(p, seen.toward);
    }
    return out;
}

fn bounce_light(p: Pixel, b: Bounce, rough: bool) -> Light {
    var out: Light;
    if b.count <= 0.0 || b.weight <= 0.0 {
        return out;
    }
    let gap = b.position - p.position;
    let toward = gap / max(length(gap), 0.0001);
    if dot(p.normal, toward) <= 0.0 || !sees(p.position, p.normal, b.position + b.normal * 0.001) {
        return out;
    }
    let light = b.light * b.weight;
    out.diffuse = light * max(dot(p.normal, toward), 0.0) * 0.318309886;
    if rough {
        out.shine = light * min(shine(p, toward), 4.0);
    }
    return out;
}

@compute @workgroup_size(8, 8)
fn share_compute(@builtin(global_invocation_id) id: vec3u) {
    if any(id.xy >= ray.size) {
        return;
    }
    luck_begin(id.xy, ray.frame, 3u);
    ray_luck = luck_next();
    let p = pixel_at(id.xy);
    if !p.there {
        var none: Kept;
        none.lamp.index = LAMP_NONE;
        keep(id.xy, false, none);
        textureStore(diffuse_out, id.xy, vec4f(0.0));
        textureStore(shine_out, id.xy, vec4f(0.0));
        return;
    }
    let kept = share_all(p, id.xy, held_at(id.xy, true));
    let mirrors = has(RAYS_MIRROR) && p.roughness < ray.mirror;
    let lamp = lamp_light(p, kept.lamp);
    let bounce = bounce_light(p, kept.bounce, !mirrors);
    let diffuse = lamp.diffuse + bounce.diffuse;
    var glossy = lamp.shine + bounce.shine;
    var away = 0.0;
    if mirrors {
        let seen = mirror_light(p, false);
        glossy += seen.rgb;
        away = seen.a;
    }
    keep(id.xy, false, kept);
    textureStore(diffuse_out, id.xy, vec4f(held_back(diffuse) * stored_exposure(), p.depth));
    textureStore(shine_out, id.xy, vec4f(held_back(glossy / shine_whole(p)) * stored_exposure(), select(away, normal_packed(p.normal), has(RAYS_BARE))));
}
