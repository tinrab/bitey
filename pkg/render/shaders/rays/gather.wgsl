#import bitey::rays::gather_surface
#import bitey::turn

struct GatherParams {
    done: u32,
    samples: u32,
    bounces: u32,
    flags: u32,
    size: vec2u,
    limit: f32,
    sky: f32,
    ambient: vec3f,
    lens: f32,
    turn: vec4f,
    backdrop: vec3f,
    focus: f32,
    seed: u32,
}

@group(2) @binding(0) var<uniform> gather: GatherParams;
@group(2) @binding(1) var<storage, read_write> gathered: array<vec4f>;
@group(2) @binding(2) var<storage, read> lamp_of: array<u32>;
@group(2) @binding(3) var sky_cube: texture_cube<f32>;
@group(2) @binding(4) var sky_sampler: sampler;
#if GUIDES
@group(2) @binding(5) var diffuse_out: texture_storage_2d<rgba8unorm, write>;
@group(2) @binding(6) var specular_out: texture_storage_2d<rgba8unorm, write>;
@group(2) @binding(7) var shine_out: texture_storage_2d<rgba16float, write>;
#endif

const GATHER_GLASS: u32 = 1u;
const GATHER_SKY_SHOWN: u32 = 2u;
const GATHER_SKIPS: u32 = 32u;
const GATHER_PANES: u32 = 12u;
const FREE_BOUNCES: u32 = 3u;
const LAMP_TRIES: u32 = 4u;

struct Lobes {
    coat: f32,
    shine: f32,
    soft: f32,
    through: f32,
    glass: f32,
}

struct Step {
    toward: vec3f,
    weight: vec3f,
    chance: f32,
    ended: bool,
}

struct First {
    hit: Hit,
    origin: vec3f,
}

struct Taken {
    light: vec3f,
    cover: f32,
}

fn sky_here(direction: vec3f) -> vec3f {
    var out = gather.ambient;
    if gather.sky > 0.0 {
        let d = turned(gather.turn, direction);
        out += textureSampleLevel(sky_cube, sky_sampler, vec3f(d.x, d.y, -d.z), 0.0).rgb * gather.sky;
    }
    return out;
}

fn first_hit(from_eye: vec3f, direction: vec3f) -> First {
    var out: First;
    out.origin = from_eye;
    for (var k = 0u; k < GATHER_SKIPS; k += 1u) {
        out.hit = trace_ray(out.origin, direction, RAY_FAR);
        if !out.hit.found {
            return out;
        }
        let instance = instances[out.hit.entity];
        let row = materials[instance.material];
        if (row.flags & TWO_SIDED) != 0u || row.transmission > 0.0 || met_front(out.hit, direction) {
            return out;
        }
        out.origin += direction * (out.hit.distance * 1.00001 + 0.0001);
        out.hit.found = false;
    }
    return out;
}

fn widths(s: Surface, brdf: Brdf) -> vec2f {
    return vec2f(mix(brdf.alpha, 1.0, s.anisotropy * s.anisotropy), brdf.alpha);
}

fn facet(normal: vec3f, grain: vec3f, wide: vec2f, toward_eye: vec3f, pair: vec2f) -> vec3f {
    let across = cross(normal, grain);
    let eye = vec3f(dot(toward_eye, grain), dot(toward_eye, across), max(dot(toward_eye, normal), 0.0001));
    let flat = normalize(vec3f(eye.xy * wide, eye.z));
    let turn = pair.x * 6.28318530717959;
    let z = (1.0 - pair.y) * (1.0 + flat.z) - flat.z;
    let r = sqrt(saturate(1.0 - z * z));
    let cap = vec3f(r * cos(turn), r * sin(turn), z) + flat;
    let found = normalize(vec3f(cap.xy * wide, max(cap.z, 0.000001)));
    return normalize(grain * found.x + across * found.y + normal * found.z);
}

fn facet_chance(normal: vec3f, grain: vec3f, wide: vec2f, toward_eye: vec3f, half_way: vec3f) -> f32 {
    let across = cross(normal, grain);
    let h = vec3f(dot(grain, half_way) / wide.x, dot(across, half_way) / wide.y, dot(normal, half_way));
    if h.z <= 0.0 {
        return 0.0;
    }
    let spread = dot(h, h);
    let d = 1.0 / (PI * wide.x * wide.y * spread * spread);
    let n_dot_v = max(dot(normal, toward_eye), 0.0001);
    let hidden = length(vec3f(dot(grain, toward_eye) * wide.x, dot(across, toward_eye) * wide.y, n_dot_v));
    return d / (2.0 * (n_dot_v + hidden));
}

fn lobes_of(met: Met, brdf: Brdf) -> Lobes {
    let s = met.surface;
    var out: Lobes;
    let coat_cosine = max(dot(s.clearcoat_normal, s.view), 0.0001);
    out.coat = s.clearcoat * varnish_fresnel(coat_cosine);
    let left = 1.0 - out.coat;
    out.shine = left * max(luminance_of(directional_albedo(brdf) * brdf.energy), 0.02);
    out.soft = left * luminance_of(brdf.diffuse);
    out.through = left * luminance_of(light_through(s));
    if met.glass != GLASS_NONE {
        out.glass = left * max(luminance_of(s.color), 0.05) * s.transmission * (1.0 - s.metallic);
    }
    let whole = out.coat + out.shine + out.soft + out.through + out.glass;
    let scale = 1.0 / max(whole, 0.000001);
    return Lobes(out.coat * scale, out.shine * scale, out.soft * scale, out.through * scale, out.glass * scale);
}

fn chance_of(s: Surface, brdf: Brdf, lobes: Lobes, toward: vec3f) -> f32 {
    let facing = dot(s.normal, toward);
    let half_way = normalize(s.view + toward);
    var out = 0.0;
    if facing > 0.0 {
        out += lobes.shine * facet_chance(s.normal, s.grain, widths(s, brdf), s.view, half_way) + lobes.soft * facing / PI;
    } else {
        out += lobes.through * -facing / PI;
    }
    if lobes.coat > 0.0 && dot(s.clearcoat_normal, toward) > 0.0 {
        let rough = varnish_roughness(s);
        out += lobes.coat * facet_chance(s.clearcoat_normal, axes_of(s.clearcoat_normal)[0], vec2f(rough * rough), s.view, half_way);
    }
    return out;
}

fn hidden_part(alpha: f32, cosine: f32) -> f32 {
    let c = max(abs(cosine), 0.0001);
    return 2.0 * c / (c + sqrt(alpha * alpha + (1.0 - alpha * alpha) * c * c));
}

fn glass_step(met: Met, brdf: Brdf, share: f32) -> Step {
    let s = met.surface;
    var out: Step;
    let coat = 1.0 - s.clearcoat * varnish_fresnel(max(dot(s.clearcoat_normal, s.view), 0.0001));
    let tint = s.color * (s.transmission * (1.0 - s.metallic) * coat / share);
    let h = facet(s.normal, axes_of(s.normal)[0], vec2f(brdf.alpha), s.view, luck_pair());
    if met.glass == GLASS_THIN {
        let bent = reflect(-s.view, h);
        out.toward = bent - 2.0 * s.normal * dot(bent, s.normal);
        if dot(out.toward, s.face_normal) >= 0.0 {
            out.toward = -s.view;
        }
        out.weight = tint * (vec3f(1.0) - fresnel(brdf.f0, brdf.f90, dot(s.view, h))) * hidden_part(brdf.alpha, dot(s.normal, out.toward));
        return out;
    }
    out.toward = refract(-s.view, h, 1.0 / max(s.ior, 1.0));
    out.ended = dot(out.toward, s.face_normal) >= 0.0;
    out.weight = tint * (vec3f(1.0) - fresnel(brdf.f0, brdf.f90, dot(s.view, h))) * hidden_part(brdf.alpha, dot(s.normal, out.toward));
    return out;
}

fn inner_step(met: Met, brdf: Brdf) -> Step {
    let s = met.surface;
    var out: Step;
    let h = facet(s.normal, axes_of(s.normal)[0], vec2f(brdf.alpha), s.view, luck_pair());
    let leaving = refract(-s.view, h, max(s.ior, 1.0));
    var kept = 1.0;
    if dot(leaving, leaving) > 0.0 {
        kept = luminance_of(fresnel(brdf.f0, brdf.f90, abs(dot(leaving, h))));
    }
    if luck_next() < kept {
        out.toward = reflect(-s.view, h);
        out.ended = dot(out.toward, s.face_normal) <= 0.0;
    } else {
        out.toward = leaving;
        out.ended = dot(out.toward, s.face_normal) >= 0.0;
    }
    out.weight = vec3f(hidden_part(brdf.alpha, dot(s.normal, out.toward)));
    return out;
}

fn next_step(met: Met, brdf: Brdf, lobes: Lobes) -> Step {
    let s = met.surface;
    var pick = luck_next();
    var out: Step;
    if pick < lobes.glass {
        return glass_step(met, brdf, lobes.glass);
    }
    pick -= lobes.glass;
    if pick < lobes.coat {
        let rough = varnish_roughness(s);
        out.toward = reflect(-s.view, facet(s.clearcoat_normal, axes_of(s.clearcoat_normal)[0], vec2f(rough * rough), s.view, luck_pair()));
    } else if pick < lobes.coat + lobes.shine {
        out.toward = reflect(-s.view, facet(s.normal, s.grain, widths(s, brdf), s.view, luck_pair()));
    } else if pick < lobes.coat + lobes.shine + lobes.soft || lobes.through <= 0.0 {
        out.toward = around_normal(s.normal, luck_pair());
    } else {
        out.toward = around_normal(-s.normal, luck_pair());
    }
    out.chance = chance_of(s, brdf, lobes, out.toward);
    let above = dot(out.toward, s.face_normal) > 0.0;
    out.ended = out.chance <= 0.0 || above != (dot(out.toward, s.normal) > 0.0);
    out.weight = layered_direct(s, brdf, out.toward, 0.0) / max(out.chance, 1.0e-20);
    return out;
}

fn open_to(position: vec3f, normal: vec3f, seen: LampSeen) -> vec3f {
    if seen.glow || (gather.flags & GATHER_GLASS) == 0u {
        return select(vec3f(0.0), vec3f(1.0), lamp_open(position, normal, seen));
    }
    ray_layers = seen.layers;
    let out = through_panes(position, normal, seen);
    ray_layers = 0u;
    return out;
}

fn film_tint(s: Surface) -> vec3f {
    if (s.flags & RAY_MATERIAL_ADD) != 0u {
        return vec3f(1.0);
    }
    return mix(vec3f(1.0), select(vec3f(0.0), s.color, (s.flags & RAY_MATERIAL_MULTIPLY) != 0u), saturate(s.alpha));
}

fn through_panes(position: vec3f, normal: vec3f, seen: LampSeen) -> vec3f {
    var start = ray_start(position, normal);
    var left = select(seen.reach * 0.999 - 0.0005, RAY_FAR, seen.reach >= RAY_FAR);
    var out = vec3f(1.0);
    for (var k = 0u; k < GATHER_PANES; k += 1u) {
        let hit = trace_ray(start, seen.toward, left);
        if !hit.found {
            return out;
        }
        let instance = instances[hit.entity];
        let row = materials[instance.material];
        if (instance.flags & 1u) != 0u {
            let film = row.flags & RAY_MATERIAL_FILM;
            if film == 0u && row.transmission <= 0.0 {
                return vec3f(0.0);
            }
            if film != 0u {
                if film != RAY_MATERIAL_ADD && (met_front(hit, seen.toward) || (row.flags & TWO_SIDED) != 0u) {
                    out *= film_tint(met_surface(hit, seen.toward).surface);
                }
            } else if met_front(hit, seen.toward) {
                out *= row.color.rgb * met_image(hit, 0u, row.color_slot).rgb * (row.transmission * (1.0 - row.metallic) * 0.92);
            } else if (row.flags & LAYERED) != 0u && k > 0u {
                out *= exp(-layer_tint(row.layers, 20u) * hit.distance);
            }
        }
        let gone = hit.distance * 1.00001 + 0.0001;
        start += seen.toward * gone;
        left -= gone;
        if left <= 0.0 {
            return out;
        }
    }
    return vec3f(0.0);
}

fn weighed(mine: f32, other: f32) -> f32 {
    let a = mine * mine;
    return a / max(a + other * other, 1.0e-30);
}

fn lamp_light(met: Met, brdf: Brdf, lobes: Lobes) -> vec3f {
    if lamp_count() == 0u {
        return vec3f(0.0);
    }
    let s = met.surface;
    lamp_layers = s.layers;
    var best: LampSeen;
    var shown = vec3f(0.0);
    var goal = 0.0;
    var sum = 0.0;
    for (var k = 0u; k < LAMP_TRIES; k += 1u) {
        let index = lamp_pick(luck_next(), luck_next());
        let seen = lamp_seen(index, luck_word(), s.position);
        let above = dot(seen.toward, s.face_normal) > 0.0;
        if luminance_of(seen.light) <= 0.0 || above != (dot(seen.toward, s.normal) > 0.0) {
            continue;
        }
        let picked = max(lamp_chance(index) * seen.share, 1.0e-20);
        var share = 1.0;
        if seen.glow {
            share = weighed(f32(LAMP_TRIES) * picked * seen.reach * seen.reach / max(seen.facing, 0.000001), chance_of(s, brdf, lobes, seen.toward));
        }
        let light = layered_direct(s, brdf, seen.toward, 0.0) * seen.light * share;
        let value = luminance_of(light);
        let weight = value / picked;
        sum += weight;
        if weight > 0.0 && luck_next() * sum < weight {
            best = seen;
            shown = light;
            goal = value;
        }
    }
    lamp_layers = 0u;
    if goal <= 0.0 {
        return vec3f(0.0);
    }
    let side = select(-s.face_normal, s.face_normal, dot(best.toward, s.face_normal) > 0.0);
    return shown * open_to(s.position, side, best) * (sum / (goal * f32(LAMP_TRIES)));
}

fn glow_share(met: Met, direction: vec3f, away: f32, chance: f32) -> f32 {
    if chance <= 0.0 || met.entity >= arrayLength(&lamp_of) {
        return 1.0;
    }
    let lamp = lamp_of[met.entity];
    if lamp == LAMP_NONE {
        return 1.0;
    }
    let count = f32(max(ray_rows[ray_rows[0].z + lamp * LAMP_ROWS + 3u].y, 1u));
    let facing = max(abs(dot(met.surface.face_normal, direction)), 0.000001);
    let other = f32(LAMP_TRIES) * lamp_chance(lamp) * away * away / max(met.area * count * facing, 1.0e-20);
    return weighed(chance, other);
}

fn calm(light: vec3f) -> vec3f {
    if gather.limit <= 0.0 {
        return light;
    }
    return light * min(1.0, gather.limit / max(luminance_of(light) * stored_exposure(), 0.000001));
}

fn path_light(from_eye: vec3f, along: vec3f) -> Taken {
    var out: Taken;
    var direction = along;
    let first = first_hit(from_eye, along);
    var hit = first.hit;
    if !hit.found {
        if gather.lens > 0.0 && (gather.flags & GATHER_SKY_SHOWN) != 0u {
            out.light = sky_here(along);
            out.cover = 1.0;
        }
        return out;
    }
    out.cover = 1.0;
    var left = vec3f(1.0);
    var chance = 0.0;
    var straight = true;
    var only_glass = true;
    var scale = 1.0;
    for (var k = 0u; k <= gather.bounces; k += 1u) {
        if !hit.found {
            if straight && gather.lens > 0.0 && (gather.flags & GATHER_SKY_SHOWN) != 0u {
                out.light += left * sky_here(direction);
            } else if straight {
                out.cover = 1.0 - saturate(luminance_of(left) / max(scale, 0.000001));
            } else if only_glass && (gather.flags & GATHER_SKY_SHOWN) == 0u {
                out.light += left * gather.backdrop;
            } else {
                out.light += calm(left * sky_here(direction));
            }
            break;
        }
        let met = met_surface(hit, direction);
        let s = met.surface;
        let film = s.flags & RAY_MATERIAL_FILM;
        if film != 0u {
            let shown = met.front || (s.flags & TWO_SIDED) != 0u;
            let alpha = saturate(s.alpha);
            let added = film == RAY_MATERIAL_ADD;
            let meeting = select(0.0, select(0.5 + 0.5 * alpha, 0.5, added), shown && film != RAY_MATERIAL_MULTIPLY);
            if luck_next() < meeting {
                left *= select(1.0, alpha, added) / meeting;
                scale *= select(1.0, select(alpha, 0.0, added) / meeting, straight);
            } else {
                if shown {
                    left *= film_tint(s) / (1.0 - meeting);
                }
                if meeting > 0.0 {
                    scale *= select(1.0, select(1.0 - alpha, 1.0, added) / (1.0 - meeting), straight);
                }
                chance = 0.0;
                hit = trace_ray(ray_start(s.position, -s.face_normal), direction, RAY_FAR);
                continue;
            }
        }
        let inside = met.glass == GLASS_THICK && !met.front;
        if inside {
            left *= exp(-s.absorption * hit.distance);
        }
        if met.unlit {
            out.light += calm(left * s.color);
        }
        if (met.front || (s.flags & TWO_SIDED) != 0u) && !(met.unlit && k == 0u) && luminance_of(met.emissive) > 0.0 {
            var glowing = s;
            glowing.emissive = met.emissive;
            out.light += calm(left * seen_glow(glowing) * glow_share(met, direction, hit.distance, chance));
        }
        if met.unlit || k == gather.bounces {
            break;
        }
        let brdf = brdf_of(s);
        var step: Step;
        if inside {
            step = inner_step(met, brdf);
            straight = false;
        } else {
            let lobes = lobes_of(met, brdf);
            out.light += calm(left * lamp_light(met, brdf, lobes));
            step = next_step(met, brdf, lobes);
            straight = straight && step.chance == 0.0 && met.glass == GLASS_THIN;
            only_glass = only_glass && step.chance == 0.0;
        }
        if step.ended {
            break;
        }
        left *= step.weight;
        chance = step.chance;
        if k >= FREE_BOUNCES {
            let stay = min(max(left.r, max(left.g, left.b)), 0.95);
            if luck_next() >= stay {
                break;
            }
            left /= stay;
        }
        direction = normalize(step.toward);
        let side = select(-s.face_normal, s.face_normal, dot(direction, s.face_normal) > 0.0);
        hit = trace_ray(ray_start(s.position, side), direction, RAY_FAR);
    }
    out.cover *= scale;
    return out;
}

#if GUIDES
const GUIDED_MIRROR: f32 = 0.5;

fn guide(pixel: vec2u, from_eye: vec3f, along: vec3f) {
    var albedos = Albedos(vec3f(0.5), vec3f(0.0));
    var away = 0.0;
    let hit = first_hit(from_eye, along).hit;
    if hit.found {
        let met = met_surface(hit, along);
        let s = met.surface;
        if !met.unlit {
            albedos = albedos_of(brdf_of(s));
        }
        if s.roughness < GUIDED_MIRROR {
            let seen = trace_ray(ray_start(s.position, s.normal), reflect(along, s.normal), RAY_FAR);
            away = select(10000.0, seen.distance, seen.found);
        }
    }
    textureStore(diffuse_out, pixel, vec4f(albedos.diffuse, 1.0));
    textureStore(specular_out, pixel, vec4f(albedos.specular, 1.0));
    textureStore(shine_out, pixel, vec4f(0.0, 0.0, 0.0, away));
}
#endif

@compute @workgroup_size(8, 8)
fn gather_compute(@builtin(global_invocation_id) id: vec3u) {
    if any(id.xy >= gather.size) {
        return;
    }
    let at = id.y * gather.size.x + id.x;
    var mean = gathered[at];
#if GUIDES
    let middle = (vec2f(id.xy) + 0.5) / vec2f(gather.size);
    let eye_there = world_at(middle, 1.0);
    guide(id.xy, eye_there, normalize(world_at(middle, 0.5) - eye_there));
#endif
    for (var k = 0u; k < gather.samples; k += 1u) {
        let turn = gather.done + k;
        luck_begin(id.xy, gather.seed + k, 5u);
        ray_luck = luck_next();
        ray_meets_glass = true;
        ray_meets_films = true;
#if GUIDES
        let uv = middle;
#else
        let uv = (vec2f(id.xy) + luck_pair()) / vec2f(gather.size);
#endif
        var from_eye = world_at(uv, 1.0);
        var along = normalize(world_at(uv, 0.5) - from_eye);
        if gather.lens > 0.0 {
            let ahead = normalize(world_at(vec2f(0.5), 0.5) - world_at(vec2f(0.5), 1.0));
            let sharp = from_eye + along * (gather.focus / dot(along, ahead));
            let pair = luck_pair();
            let turned_by = pair.x * 6.28318530717959;
            let axes = axes_of(ahead);
            from_eye += (axes[0] * cos(turned_by) + axes[1] * sin(turned_by)) * (gather.lens * sqrt(pair.y));
            along = normalize(sharp - from_eye);
        }
        let taken = path_light(from_eye, along);
        let whole = vec4f(taken.light, taken.cover);
        if turn == 0u {
            mean = vec4f(0.0);
        }
        if all(whole >= vec4f(0.0)) && all(whole <= vec4f(1.0e30)) {
            mean += (whole - mean) / f32(turn + 1u);
        }
    }
    gathered[at] = mean;
}
