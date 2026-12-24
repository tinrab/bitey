#import bitey::rays::mirror

@group(2) @binding(8) var glass_out: texture_storage_2d<rgba16float, write>;
@group(2) @binding(9) var glass_last: texture_2d<f32>;
@group(2) @binding(10) var through_out: texture_storage_2d<rgba16float, write>;
@group(2) @binding(11) var through_last: texture_2d<f32>;

const GLASS_LAYERS: u32 = 4u;
const GLASS_TURNS: u32 = 3u;
const GLASS_SIDES: u32 = 8u;
const FILM_TRIES: u32 = 8u;
const FILM_BOTH_SIDES: u32 = 4u;
const GLASS_LAYERED: u32 = 128u;

struct Inside {
    ior: f32,
    dispersion: f32,
    absorption: vec3f,
    solid: bool,
}

var<private> glass_first: HitSurface;
var<private> glass_film: bool = false;

fn inside_of(entity: u32) -> Inside {
    let instance = instances[entity];
    let row = materials[instance.material];
    let half_size = meshes[instance.mesh].half_size;
    var out = Inside(1.5, 0.0, vec3f(0.0), min(half_size.x, min(half_size.y, half_size.z)) >= 0.0001);
    if (row.flags & GLASS_LAYERED) != 0u {
        let at = row.layers;
        out.ior = max(bitcast<f32>(material_words[at + 18u]), 1.0);
        out.solid = out.solid && bitcast<f32>(material_words[at + 19u]) != 0.0;
        out.absorption = vec3f(bitcast<f32>(material_words[at + 20u]), bitcast<f32>(material_words[at + 21u]), bitcast<f32>(material_words[at + 22u]));
        out.dispersion = bitcast<f32>(material_words[at + 23u]);
    }
    return out;
}

fn frosted(normal: vec3f, toward: vec3f, roughness: f32) -> vec3f {
    let alpha = roughness * roughness;
    if alpha < 0.0004 {
        return normal;
    }
    let axes = axes_of(normal);
    let eye = vec3f(-dot(axes[0], toward), -dot(axes[1], toward), max(-dot(axes[2], toward), 0.0001));
    return axes * facing_half(eye, alpha, luck_pair());
}

fn light_behind(p: Pixel, turn: u32) -> vec4f {
    let own = inside_of(glass_first.entity);
    if !own.solid {
        return vec4f(0.0);
    }
    var kept = vec3f(1.0);
    var apart = 0.0;
    if own.dispersion > 0.0 {
        kept = vec3f(vec3u(0u, 1u, 2u) == vec3u(turn % 3u)) * 3.0;
        apart = (own.ior - 1.0) * 0.025 * own.dispersion * (f32(turn % 3u) - 1.0);
    }
    var position = p.position;
    var side = -glass_first.face_normal;
    var toward = refract(-p.eye, frosted(p.normal, -p.eye, p.roughness), 1.0 / (own.ior + apart));
    var within = own;
    var inside = true;
    for (var k = 0u; k < GLASS_SIDES; k += 1u) {
        let hit = trace_ray(ray_start(position, side), toward, ray.most);
        if !hit.found {
            if ray.beyond == 0u {
                return vec4f(0.0);
            }
            let beyond = select(ray.backdrop, sky_light(toward), ray.beyond == 1u);
            return vec4f(held_back(beyond * kept) * stored_exposure(), 1.0);
        }
        let s = hit_surface(hit, toward);
        if inside {
            kept *= exp(-within.absorption * hit.distance);
        }
        let row = materials[instances[hit.entity].material];
        if row.transmission <= 0.0 {
            break;
        }
        let next = inside_of(hit.entity);
        position = s.position;
        if !next.solid {
            kept *= s.color * row.transmission;
            side = -s.face_normal;
            continue;
        }
        let ior = next.ior + select(0.0, apart, next.dispersion > 0.0);
        let bent = refract(toward, frosted(s.normal, toward, s.roughness), select(1.0 / ior, ior, inside));
        if dot(bent, bent) == 0.0 {
            toward = reflect(toward, s.normal);
            side = s.face_normal;
            continue;
        }
        if !inside {
            kept *= s.color * row.transmission;
        }
        toward = bent;
        side = -s.face_normal;
        within = next;
        inside = !inside;
    }
    ray_meets_glass = false;
    let light = light_along(position, side, toward, kept, p.roughness < SHARP, true);
    ray_meets_glass = true;
    return vec4f(held_back(light.rgb) * stored_exposure(), 1.0);
}

fn film_light(p: Pixel) -> vec3f {
    var out = vec3f(0.0);
    if has(RAYS_DIRECT) {
        lamps_that_glow = true;
        out += held_back(direct_at(p.position, p.normal, FILM_TRIES, glass_first.entity));
        lamps_that_glow = false;
    }
    if has(RAYS_BOUNCE) {
        let toward = around_normal(p.normal, luck_pair());
        let hit = trace_ray(ray_start(p.position, p.normal), toward, ray.most);
        if hit.found {
            out += held_back(light_from_hit(hit_surface(hit, toward)));
        } else {
            out += held_back(sky_soft(toward));
        }
    }
    return out * stored_exposure();
}

fn glass_pixel(pixel: vec2u) -> Pixel {
    var out: Pixel;
    let at = full_pixel(pixel);
    let uv = (vec2f(at) + 0.5) / vec2f(ray.full);
    let depth = textureLoad(pixel_depth, at, 0);
    var start = world_at(uv, 1.0);
    let gap = world_at(uv, max(depth, 0.0000001)) - start;
    let direction = normalize(gap);
    var left = min(select(length(gap) * 0.9995, ray.most, depth <= 0.0), ray.most);
    ray_meets_glass = true;
    ray_finds_films = true;
    for (var k = 0u; k < GLASS_LAYERS && left > 0.0; k += 1u) {
        let hit = trace_ray(start, direction, left);
        if !hit.found {
            break;
        }
        let row = materials[instances[hit.entity].material];
        let film = row.transmission <= 0.0 && (row.flags & RAY_MATERIAL_LIT_FILM) != 0u && (hit.front || (row.flags & FILM_BOTH_SIDES) != 0u);
        if !film && (row.transmission <= 0.0 || !has(RAYS_MIRROR)) {
            let step = hit.distance + 0.0005;
            start += direction * step;
            left -= step;
            continue;
        }
        let s = hit_surface(hit, direction);
        glass_film = film;
        out.there = film || row.normal_slot <= 1u;
        out.position = s.position;
        glass_first = s;
        out.depth = max(dot(s.position - view.eye, view_forward()), 0.0001);
        out.roughness = clamp(s.roughness, 0.0, 1.0);
        out.eye = -direction;
        out.normal = select(s.face_normal, s.normal, dot(s.normal, out.eye) > 0.0);
        break;
    }
    ray_meets_glass = false;
    ray_finds_films = false;
    return out;
}

@compute @workgroup_size(8, 8)
fn glass_compute(@builtin(global_invocation_id) id: vec3u) {
    if any(id.xy >= ray.size) {
        return;
    }
    luck_begin(id.xy, ray.frame, 5u);
    ray_luck = luck_next();
    let p = glass_pixel(id.xy);
    if !p.there || (!glass_film && p.roughness >= ray.mirror) {
        textureStore(glass_out, id.xy, vec4f(0.0));
        textureStore(through_out, id.xy, vec4f(0.0));
        return;
    }
    let whole = shine_whole(p) / stored_exposure();
    var sum = vec3f(0.0);
    var most = vec3f(0.0);
    var behind = vec4f(0.0);
    var behind_most = vec3f(0.0);
    for (var k = 0u; k < GLASS_TURNS; k += 1u) {
        if glass_film {
            sum += film_light(p);
            continue;
        }
        let one = held_back(mirror_light(p, true).rgb) / whole;
        sum += one;
        most = max(most, one);
        ray_meets_glass = true;
        let through = light_behind(p, k);
        ray_meets_glass = false;
        behind += through;
        behind_most = max(behind_most, through.rgb);
    }
    var light = sum / f32(GLASS_TURNS);
    behind /= f32(GLASS_TURNS);
    let spot = last_place(p.position);
    let still = distance(spot, vec2f(id.xy) + 0.5) < 0.75;
    let at = select(vec2i(floor(spot)), vec2i(id.xy), still);
    if !has(RAYS_FRESH) && inside_picture(at) {
        let last = textureLoad(glass_last, at, 0);
        let same = abs(last.a - p.depth) < p.depth * 0.05 + 0.02;
        if last.a > 0.0 && same {
            let before = last.rgb * (stored_exposure() / stored_before());
            let kept = select(min(before, most * 2.0 + 0.05), before, glass_film);
            let share = select(select(0.6, 0.92, still), 0.94, glass_film);
            light = mix(light, kept, share);
            let old = textureLoad(through_last, at, 0);
            behind = mix(behind, vec4f(min(old.rgb * (stored_exposure() / stored_before()), behind_most * 2.0 + 0.05), old.a), share);
        }
    }
    textureStore(glass_out, id.xy, vec4f(min(light, vec3f(60000.0)), p.depth));
    textureStore(through_out, id.xy, min(behind, vec4f(60000.0)));
}
