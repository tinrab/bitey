#import bitey::rays::goals

const SHARP: f32 = 0.25;

fn facing_half(toward_eye: vec3f, alpha: f32, pair: vec2f) -> vec3f {
    let wide = normalize(vec3f(toward_eye.xy * alpha, toward_eye.z));
    let turn = pair.x * 6.28318530717959;
    let z = (1.0 - pair.y) * (1.0 + wide.z) - wide.z;
    let sine = sqrt(saturate(1.0 - z * z));
    let half_way = vec3f(sine * cos(turn), sine * sin(turn), z) + wide;
    return normalize(vec3f(half_way.xy * alpha, max(half_way.z, 0.000001)));
}

fn mirror_light(p: Pixel, lamps_too: bool) -> vec4f {
    let rough = clamp(p.roughness, 0.02, 1.0);
    let alpha = rough * rough;
    let axes = axes_of(p.normal);
    let eye = vec3f(dot(axes[0], p.eye), dot(axes[1], p.eye), max(dot(axes[2], p.eye), 0.0001));
    let half_way = facing_half(eye, alpha, luck_pair());
    let out = reflect(-eye, half_way);
    if out.z <= 0.0 {
        return vec4f(0.0);
    }
    let a2 = alpha * alpha;
    let smith_v = sqrt(a2 + (1.0 - a2) * eye.z * eye.z);
    let smith_l = sqrt(a2 + (1.0 - a2) * out.z * out.z);
    let shown = out.z * (eye.z + smith_v) / max(eye.z * smith_l + out.z * smith_v, 0.000001);
    return light_along(p.position, p.normal, axes * out, vec3f(shown), p.roughness < SHARP, lamps_too);
}

fn light_along(from_position: vec3f, from_normal: vec3f, direction: vec3f, whole: vec3f, sharp: bool, lamps_too: bool) -> vec4f {
    var toward = direction;
    var share = whole;
    var position = from_position;
    var normal = from_normal;
    var light = vec3f(0.0);
    var away = 0.0;
    for (var k = 0u; k < 4u; k += 1u) {
        let hit = trace_ray(ray_start(position, normal), toward, ray.most);
        if !hit.found {
            light += share * sky_light(toward);
            away = select(away, 10000.0, k == 0u);
            break;
        }
        let s = hit_surface(hit, toward);
        if k == 0u {
            away = hit.distance;
        }
        light += share * (plain_color(s) + select(vec3f(0.0), s.emissive, sharp || lamps_too || !has(RAYS_DIRECT)));
        if s.unlit {
            break;
        }
        if sharp && s.metallic > 0.5 && s.roughness < SHARP && k < 3u {
            share *= s.color;
            position = s.position;
            normal = s.normal;
            toward = around_cone(reflect(toward, s.normal), s.roughness * s.roughness, luck_pair());
            if dot(toward, s.face_normal) <= 0.0 {
                break;
            }
            continue;
        }
        if !sharp {
            light += share * bounce_color(s) * light_on(s);
            break;
        }
        var found = 0.5 * (direct_at(s.position, s.normal, 8u, s.entity) + direct_at(s.position, s.normal, 8u, s.entity));
        let onward = around_normal(s.normal, luck_pair());
        let next = trace_ray(ray_start(s.position, s.normal), onward, ray.most);
        if next.found {
            found += light_from_later_hit(hit_surface(next, onward));
        } else {
            found += sky_soft(onward);
        }
        light += share * bounce_color(s) * found;
        break;
    }
    return vec4f(light, away);
}
