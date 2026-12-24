#import bitey::core
#import bitey::pbr
#import bitey::light_rows
#import bitey::tables

fn area_edge(a: vec3f, b: vec3f) -> f32 {
    let turn = cross(a, b);
    let sine = length(turn);
    let angle = atan2(sine, dot(a, b));
    return turn.z * select(1.0, angle / max(sine, 0.000001), sine > 0.000001);
}

fn area_seen(corners: array<vec3f, 4>) -> f32 {
    var from_corners = corners;
    var kept: array<vec3f, 5>;
    var count = 0u;
    for (var i = 0u; i < 4u; i += 1u) {
        let a = from_corners[i];
        let b = from_corners[(i + 1u) & 3u];
        if a.z > 0.0 && count < 5u {
            kept[count] = normalize(a);
            count += 1u;
        }
        if (a.z > 0.0) != (b.z > 0.0) && count < 5u {
            var cut = mix(a, b, a.z / (a.z - b.z));
            cut.z = 0.0;
            kept[count] = cut / max(length(cut), 0.0000001);
            count += 1u;
        }
    }
    if count < 3u {
        return 0.0;
    }
    var sum = 0.0;
    for (var i = 0u; i < count; i += 1u) {
        let next = select(i + 1u, 0u, i + 1u == count);
        sum += area_edge(kept[i], kept[next]);
    }
    return saturate(abs(sum) / (2.0 * PI));
}

fn area_glow(frame: LightFrame, center: vec3f, direction: vec3f, position: vec3f, ray: vec3f, rough: f32) -> vec3f {
    if frame.picture == 0u {
        return vec3f(1.0);
    }
    let gap = max(dot(position - center, direction), 0.0001);
    let toward = max(-dot(ray, direction), 0.05);
    let reach = min(gap / toward, 4.0 * gap + frame.half_width + frame.half_height);
    let hit = position + ray * reach - center;
    let size = 2.0 * vec2f(frame.half_width, frame.half_height);
    let uv = clamp(vec2f(-dot(hit, frame.right), -dot(hit, frame.up)) / size + 0.5, vec2f(0.0), vec2f(1.0));
    let blur = clamp(rough * 1.5 * reach / max(max(size.x, size.y), 0.0001), 0.0, 1.0);
    let level = clamp(frame.levels + log2(max(blur, 0.0001)), 0.0, frame.levels);
    let least = 0.5 * exp2(level) / max(frame.texels, 1.0);
    return texture_color_at(frame.picture, clamp(uv, vec2f(min(least, 0.5)), vec2f(1.0 - min(least, 0.5))), level).rgb;
}

struct AreaPanel {
    a: vec3f,
    b: vec3f,
    c: vec3f,
    d: vec3f,
}

fn area_shares(panel: AreaPanel, normal: vec3f, view: vec3f, roughness: f32) -> vec2f {
    let along = view - normal * dot(normal, view);
    let squared = dot(along, along);
    let side = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(normal.y) > 0.9);
    let first = normalize(select(cross(side, normal), along, squared > 0.000001));
    let second = cross(normal, first);
    let turned = transpose(mat3x3f(first, second, normal));
    let a = turned * panel.a;
    let b = turned * panel.b;
    let c = turned * panel.c;
    let d = turned * panel.d;
    let spread = area_seen(array<vec3f, 4>(a, b, c, d));
    let place = vec2f(sqrt(saturate(1.0 - max(dot(normal, view), 0.0001))), clamp(roughness, 0.045, 1.0));
    let fit = textureSampleLevel(light_tables, clamp_sampler, area_table_at(place), 0.0);
    let back = mat3x3f(vec3f(fit.x, 0.0, fit.z), vec3f(0.0, 1.0, 0.0), vec3f(fit.y, 0.0, fit.w));
    return vec2f(spread, area_seen(array<vec3f, 4>(back * a, back * b, back * c, back * d)));
}

fn area_light(surface: Surface, brdf: Brdf, frame: LightFrame, center: vec3f, direction: vec3f) -> vec3f {
    let normal = surface.normal;
    let middle = center - surface.position;
    let right = frame.right * frame.half_width;
    let up = frame.up * frame.half_height;
    let panel = AreaPanel(middle - right - up, middle + right - up, middle + right + up, middle - right + up);
    let shares = area_shares(panel, normal, surface.view, surface.roughness);
    var total = vec3f(0.0);
    if shares.x + shares.y > 0.0 {
        let rough = clamp(surface.roughness, 0.045, 1.0);
        var open = surface;
        open.occlusion = 1.0;
        let diffuse = shares.x * area_glow(frame, center, direction, surface.position, normalize(mix(normal, -direction, 0.6)), 1.0);
        let specular = shares.y * area_glow(frame, center, direction, surface.position, reflection_direction(surface, brdf), rough * rough);
        total = ambient_light(open, brdf, diffuse, specular);
    }
#if LAYERS
    if surface.through > 0.0 {
        let behind = area_shares(panel, -normal, surface.view, 1.0).x;
        total += behind * area_glow(frame, center, direction, surface.position, normalize(mix(-normal, -direction, 0.6)), 1.0) * light_through(surface);
    }
    if surface.clearcoat > 0.0 {
        let rough = varnish_roughness(surface);
        let mirrored = area_shares(panel, surface.clearcoat_normal, surface.view, rough).y;
        let share = varnish_albedo(surface);
        let glow = area_glow(frame, center, direction, surface.position, reflect(-surface.view, surface.clearcoat_normal), rough * rough);
        total = total * (1.0 - share) + mirrored * share * glow;
    }
#endif
    return total;
}
