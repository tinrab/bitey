#import bitey::rays::paths

const FEED_TILE: u32 = 4u;
const FEED_BOUNCES: u32 = 3u;

@compute @workgroup_size(8, 8)
fn feed_compute(@builtin(global_invocation_id) id: vec3u) {
    luck_begin(id.xy, ray.frame, 1u);
    let pixel = id.xy * FEED_TILE + vec2u(luck_word() % FEED_TILE, luck_word() % FEED_TILE);
    if any(pixel >= ray.size) {
        return;
    }
    let start = pixel_at(pixel);
    if !start.there {
        return;
    }
    ray_luck = luck_next();
    var places: array<vec3f, FEED_BOUNCES>;
    var faces: array<vec3f, FEED_BOUNCES>;
    var colors: array<vec3f, FEED_BOUNCES>;
    var direct: array<vec3f, FEED_BOUNCES>;
    var glows: array<vec3f, FEED_BOUNCES>;
    var count = 0u;
    var tail = vec3f(0.0);
    var position = start.position;
    var normal = start.normal;
    for (var k = 0u; k < FEED_BOUNCES; k += 1u) {
        let toward = around_normal(normal, luck_pair());
        let hit = trace_ray(ray_start(position, normal), toward, ray.most);
        if !hit.found {
            tail = sky_soft(toward);
            break;
        }
        let s = hit_surface(hit, toward);
        places[count] = s.position;
        faces[count] = s.face_normal;
        colors[count] = select(bounce_color(s), vec3f(0.0), s.unlit);
        glows[count] = plain_color(s);
        direct[count] = direct_at(s.position, s.normal, 6u, s.entity);
        position = s.position;
        normal = s.normal;
        count += 1u;
        if k == FEED_BOUNCES - 1u {
            tail = cache_read(s.position, s.face_normal).rgb;
            tail = max(tail - direct[k], vec3f(0.0));
        }
    }
    for (var back = 0u; back < count; back += 1u) {
        let k = count - 1u - back;
        let all = held_back(direct[k] + tail);
        cache_add(places[k], faces[k], all);
        tail = glows[k] + colors[k] * all;
    }
}
