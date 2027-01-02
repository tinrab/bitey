#import bitey::core
#import bitey::flat_words
#if !DEPTH
#import bitey::scene_fog
#endif
#if FLAT_LIGHT || LIT
#import bitey::light
#endif
#if FLAT_LIGHT
#import bitey::flat_light
#endif
#if LIT
#import bitey::pbr
#import bitey::material_light
#endif
#import bitey::layers
#if EFFECT
#import bitey::sprite_effects
#endif
#if LETTER
#import bitey::color_spaces
#import bitey::letter
#endif

const SPRITE_CAMERA: u32 = 1u;
const SPRITE_UPRIGHT: u32 = 2u;
const SPRITE_CRISP: u32 = 4u;
const SPRITE_LETTER: u32 = 0x100u;
const SPRITE_PIXELS: u32 = 0x200u;
const SPRITE_ON_TOP: u32 = 0x400u;
const SPRITE_COLORS: u32 = 0x800u;
const SPRITE_TURNED: u32 = 0x1000u;
const SPRITE_FLIP_X: u32 = 8u;
const SPRITE_FLIP_Y: u32 = 16u;
const SPRITE_ADD: u32 = 128u;
const SPRITE_OPAQUE: u32 = 0x8000u;

const SLICE_STRETCH: u32 = 0u;
const SLICE_HIDDEN: u32 = 3u;

struct SpriteVertex {
    @invariant @builtin(position) position: vec4f,
    @location(0) local: vec2f,
    @location(1) world: vec3f,
    @location(2) @interpolate(flat) color: vec4f,
    @location(3) @interpolate(flat) row: vec4u,
    @location(4) @interpolate(flat) region: vec4f,
    @location(5) @interpolate(flat) right: vec3f,
    @location(6) @interpolate(flat) up: vec3f,
#if MOTION
    @location(7) now: vec3f,
    @location(8) last: vec3f,
#endif
}

struct SpriteIn {
    local: vec2f,
    world: vec3f,
    tint: vec4f,
    slot: u32,
    flags: u32,
    more: u32,
    region: vec4f,
    texel: vec2f,
    across: vec2f,
    down: vec2f,
    params: vec4f,
    others: vec4f,
    image: u32,
    pixel: vec2f,
    step: f32,
}

struct SpriteSurface {
    color: vec4f,
    glow: f32,
}

struct SpritePlace {
    uv: vec2f,
    scale: vec2f,
    seen: bool,
    whole: vec2<bool>,
}

fn sprite_safe(v: vec3f, other: vec3f) -> vec3f {
    let size = length(v);
    return select(other, v / size, size > 0.00001);
}

struct SpriteAxes {
    right: vec3f,
    up: vec3f,
}

fn sprite_faced(axes: SpriteAxes, flags: u32, view_right: vec3f, view_up: vec3f, view_back: vec3f) -> SpriteAxes {
    var out = axes;
    if (flags & SPRITE_CAMERA) != 0u {
        out.right = view_right * length(axes.right);
        out.up = view_up * length(axes.up);
    } else if (flags & SPRITE_UPRIGHT) != 0u {
        let pole = vec3f(0.0, 1.0, 0.0);
        out.right = sprite_safe(cross(pole, view_back), view_right) * length(axes.right);
        out.up = pole * length(axes.up);
    }
    return out;
}

fn sprite_texel_size(slot: u32, region: vec4f, more: u32) -> vec2f {
    let size = texture_size(slot);
    let texels = max(abs(region.zw - region.xy) * size, vec2f(0.0001));
    if more == 0u {
        return 1.0 / texels;
    }
    if sprite_words[more + 21u] != 0u {
        let own = max(flat_pair(more + 19u), vec2f(0.0001));
        let borders = flat_four(more + 26u);
        let middle = max(texels - vec2f(borders.x + borders.y, borders.z + borders.w) * size, vec2f(0.0001));
        return flat_pair(more + 30u) / middle / own;
    }
    return 1.0 / (texels * max(abs(flat_pair(more + 4u)), vec2f(0.0001)));
}

@vertex
fn sprite_vertex(@builtin(vertex_index) vertex: u32, @builtin(instance_index) instance: u32) -> SpriteVertex {
#if MOTION
    let pose = sprite_words[instance];
    let at = sprite_words[pose];
#else
    let at = sprite_words[instance];
#endif
    var center = flat_three(at);
    let anchor = flat_pair(at + 9u);
    var region = flat_four(at + 11u);
    let slot = sprite_words[at + 19u];
    let flags = sprite_words[at + 20u];
    let more = sprite_words[at + 22u];
    var corner = vec2f(f32((0x32u >> vertex) & 1u), f32((0x2Cu >> vertex) & 1u));
#if MORE
    if more != 0u {
        let grow = flat_float(more + 32u);
        if grow > 0.0 {
            let texel = sprite_texel_size(slot, region, more);
            corner += (corner * 2.0 - 1.0) * grow * select(texel, texel.yx, (flags & SPRITE_TURNED) != 0u);
        }
    }
#endif
    let view_right = vec3f(view.world_to_view[0].x, view.world_to_view[1].x, view.world_to_view[2].x);
    let view_up = vec3f(view.world_to_view[0].y, view.world_to_view[1].y, view.world_to_view[2].y);
    let view_back = vec3f(view.world_to_view[0].z, view.world_to_view[1].z, view.world_to_view[2].z);
    let faced = sprite_faced(SpriteAxes(flat_three(at + 3u), flat_three(at + 6u)), flags, view_right, view_up, view_back);
    var right = faced.right;
    var up = faced.up;
    if (flags & SPRITE_PIXELS) != 0u {
        let reach = max((view.world_to_clip * vec4f(center, 1.0)).w, 0.0) * 2.0 / (view.view_to_clip[1].y * view.size.y);
        right *= reach;
        up *= reach;
    }
#if SHADOW
    if (flags & (SPRITE_CAMERA | SPRITE_UPRIGHT)) != 0u {
        let half = length(right) * 0.5;
        if view.view_to_clip[3].w == 0.0 {
            let away = center - view.eye;
            let grown = 1.0 + half / max(length(away), 0.0001);
            center = view.eye + away * grown;
            right *= grown;
            up *= grown;
        } else {
            center -= view_back * half;
        }
    }
#endif
    let world = center + right * (corner.x - anchor.x) + up * (corner.y - anchor.y);
    var out: SpriteVertex;
    out.position = view.world_to_clip * vec4f(world, 1.0);
    if pixel_snaps() {
        let turned = abs((view.world_to_clip * vec4f(right, 0.0)).y) > 0.00001;
        let fixed = select(center - right * anchor.x + up * (1.0 - anchor.y), center, turned);
        out.position += pixel_shift(view.world_to_clip * vec4f(fixed, 1.0));
    }
    if (flags & SPRITE_ON_TOP) != 0u && out.position.w > 0.0 {
        out.position.z = out.position.w;
    }
    out.local = select(vec2f(corner.x, 1.0 - corner.y), corner.yx, (flags & SPRITE_TURNED) != 0u);
#if !MORE
    if (flags & SPRITE_FLIP_X) != 0u {
        region = region.zyxw;
    }
    if (flags & SPRITE_FLIP_Y) != 0u {
        region = region.xwzy;
    }
#endif
    out.world = world;
    out.color = flat_four(at + 15u);
    out.row = vec4u(slot, flags, more, sprite_words[at + 21u]);
    out.region = region;
    out.right = right;
    out.up = up;
#if MOTION
    let last_up = view.previous_up.xyz;
    let last_back = view.previous_back.xyz;
    let last = sprite_faced(SpriteAxes(flat_three(pose + 4u), flat_three(pose + 7u)), flags, cross(last_up, last_back), last_up, last_back);
    let there = flat_three(pose + 1u) + last.right * (corner.x - anchor.x) + last.up * (corner.y - anchor.y);
    out.now = out.position.xyw;
    out.last = (view.previous_world_to_clip * vec4f(there, 1.0)).xyw;
#endif
    return out;
}

fn slice_axis(at: f32, length_: f32, first: f32, last: f32, uv_first: f32, uv_last: f32, pitch: f32, mode: u32) -> vec3f {
    let distance = at * length_;
    if distance < first {
        return vec3f(distance / first * uv_first, uv_first / first * length_, 0.0);
    }
    if distance > length_ - last {
        return vec3f(1.0 - (length_ - distance) / last * uv_last, uv_last / last * length_, 0.0);
    }
    let room = max(length_ - first - last, 0.000001);
    let middle = 1.0 - uv_first - uv_last;
    var step = room;
    if mode == 1u && pitch > 0.0 {
        step = pitch;
    } else if mode == 2u && pitch > 0.0 {
        step = room / max(round(room / pitch), 1.0);
    }
    let along = min(fract((distance - first) / step + 0.000001), 0.999999);
    return vec3f(uv_first + along * middle, middle / step * length_, 1.0);
}

fn slice_middle(at: f32, length_: f32, first: f32, last: f32) -> bool {
    let distance = at * length_;
    return distance >= first && distance <= length_ - last;
}

fn sprite_place(in: SpriteIn, local: vec2f) -> SpritePlace {
    var out: SpritePlace;
    out.seen = all(local >= vec2f(0.0)) && all(local <= vec2f(1.0));
    var p = local;
    var scale = in.region.zw - in.region.xy;
    if in.more != 0u {
        if (in.flags & SPRITE_FLIP_X) != 0u {
            p.x = 1.0 - p.x;
            scale.x = -scale.x;
        }
        if (in.flags & SPRITE_FLIP_Y) != 0u {
            p.y = 1.0 - p.y;
            scale.y = -scale.y;
        }
        let modes = sprite_words[in.more + 21u];
        if modes != 0u {
            let size = flat_pair(in.more + 19u);
            let units = flat_four(in.more + 22u);
            let whole = max(abs(in.region.zw - in.region.xy), vec2f(0.000001));
            let borders = flat_four(in.more + 26u) / whole.xxyy;
            let pitch = flat_pair(in.more + 30u);
            let central = slice_middle(p.x, size.x, units.x, units.y) && slice_middle(p.y, size.y, units.z, units.w);
            let mode = select(modes & 3u, (modes >> 2u) & 3u, central);
            let x = slice_axis(p.x, size.x, units.x, units.y, borders.x, borders.y, pitch.x, mode);
            let y = slice_axis(p.y, size.y, units.z, units.w, borders.z, borders.w, pitch.y, mode);
            if mode == SLICE_HIDDEN && (x.z + y.z) > 0.0 {
                out.seen = false;
            }
            p = vec2f(x.x, y.x);
            scale *= vec2f(x.y, y.y);
        } else {
            let repeat = flat_pair(in.more + 4u);
            let moved = flat_pair(in.more + 6u) + flat_pair(in.more + 8u) * view.time;
            let turns = (repeat != vec2f(1.0)) | (moved != vec2f(0.0));
            p = select(p, fract(p * repeat + moved), turns);
            scale *= repeat;
            out.whole = turns & vec2<bool>(all(in.region == vec4f(0.0, 0.0, 1.0, 1.0)));
        }
    }
    out.uv = mix(in.region.xy, in.region.zw, p);
    out.scale = scale;
    return out;
}

fn sprite_sample(slot: u32, region: vec4f, uv: vec2f, dx: vec2f, dy: vec2f, crisp: bool, whole: vec2<bool>) -> vec4f {
    let size = texture_size(slot);
    let low = min(region.xy, region.zw) * size;
    let high = max(region.xy, region.zw) * size;
    let reach = select((abs(dx) + abs(dy)) * size, vec2f(1.0), pixel_snaps());
    if crisp && max(reach.x, reach.y) < 1.01 {
        return texture_color_texels(slot, uv * size, floor(low + 0.5), ceil(high - 0.5), reach);
    }
    if any(whole) {
        return texture_color_grad(slot, select(clamp(uv, 0.5 / size, 1.0 - 0.5 / size), uv, whole), dx, dy);
    }
    return texture_color_part(slot, uv, vec4f(low, high) / size.xyxy, dx, dy);
}

fn sprite_texel(in: SpriteIn, local: vec2f) -> vec4f {
    let place = sprite_place(in, local);
    if !place.seen {
        return vec4f(0.0);
    }
    return sprite_sample(in.slot, in.region, place.uv, in.across * place.scale, in.down * place.scale, (in.flags & SPRITE_CRISP) != 0u, place.whole);
}

fn sprite_near(in: SpriteIn, texels: vec2f) -> vec4f {
    return sprite_texel(in, in.local + texels * in.texel);
}

fn sprite_in(v: SpriteVertex) -> SpriteIn {
    var in: SpriteIn;
    in.local = v.local;
    in.world = v.world;
    in.tint = v.color;
    in.slot = v.row.x;
    in.flags = v.row.y;
    in.region = v.region;
    in.across = dpdx(v.local);
    in.down = dpdy(v.local);
    in.pixel = v.position.xy;
    in.step = max(length(dpdx(v.world.xy)), 0.000001);
#if MORE
    in.more = v.row.z;
    if in.more != 0u {
        in.params = flat_four(in.more + 10u);
        in.others = flat_four(in.more + 14u);
        in.image = sprite_words[in.more + 18u];
    }
#endif
#if EFFECT || OWN
    in.texel = sprite_texel_size(in.slot, in.region, in.more);
#endif
    return in;
}

#if LETTER
fn sprite_letter(in: SpriteIn) -> SpriteSurface {
    var out: SpriteSurface;
    let low = min(in.region.xy, in.region.zw);
    let high = max(in.region.xy, in.region.zw);
    let size = texture_size(in.slot);
    let scale = (in.region.zw - in.region.xy) * size;
    let uv = clamp(mix(in.region.xy, in.region.zw, in.local), low, high);
    if (in.flags & SPRITE_COLORS) != 0u {
        let next = vec2f(high.x - low.x + 2.0 / size.x, 0.0);
        let ink = texture_color_inside_at(in.slot, uv + next * 3.0, 0.0).r;
        out.color = vec4f(in.tint.rgb, ink * in.tint.a);
        if (in.flags & SPRITE_LETTER) == 0u {
            let red = texture_color_inside_at(in.slot, uv, 0.0).r;
            let green = texture_color_inside_at(in.slot, uv + next, 0.0).r;
            let blue = texture_color_inside_at(in.slot, uv + next * 2.0, 0.0).r;
            out.color = vec4f(to_linear(min(vec3f(red, green, blue) / max(ink, 0.0001), vec3f(1.0))), ink * in.tint.a);
        }
        out.glow = 1.0;
        return out;
    }
    let value = texture_color_inside_at(in.slot, uv, 0.0).r;
    let grow = (f32((in.flags >> 16u) & 255u) / 255.0 - 0.5) * 2.0 * LETTER_REACH;
    let soft = f32(in.flags >> 24u) / 255.0 * LETTER_REACH;
    let cover = letter_cover(value, letter_footprint(in.across * scale, in.down * scale), grow, soft);
    out.color = vec4f(in.tint.rgb, in.tint.a * letter_ink(cover, in.tint.rgb));
    return out;
}
#endif

fn sprite_found(in: SpriteIn) -> SpriteSurface {
#if EFFECT || OWN
    return sprite_surface(in);
#else
    var out: SpriteSurface;
#if MORE
    out.color = sprite_texel(in, in.local) * in.tint;
#else
#if LETTER
    out = sprite_letter(in);
#else
    let uv = mix(in.region.xy, in.region.zw, in.local);
    let scale = in.region.zw - in.region.xy;
    out.color = sprite_sample(in.slot, in.region, uv, in.across * scale, in.down * scale, (in.flags & SPRITE_CRISP) != 0u, vec2<bool>(false)) * in.tint;
#endif
#endif
    return out;
#endif
}

fn sprite_clip(in: SpriteIn) -> f32 {
    if in.more == 0u {
        return 1.0;
    }
    let clip = sprite_words[in.more + 3u];
    if clip == 0u {
        return 1.0;
    }
    return clip_share(clip, in.world.xy, in.step);
}

fn sprite_cutoff(in: SpriteIn) -> f32 {
    if in.more == 0u {
        return 0.5;
    }
    return flat_float(in.more + 1u);
}

#if DEPTH
fn sprite_leaves_out(v: SpriteVertex) -> bool {
    let in = sprite_in(v);
    return sprite_found(in).color.a * sprite_clip(in) < sprite_cutoff(in);
}

#if MOTION
@fragment
fn sprite_fragment(v: SpriteVertex) -> @location(0) vec2f {
    if sprite_leaves_out(v) {
        discard;
    }
    return motion_between(v.now, v.last);
}
#else
@fragment
fn sprite_fragment(v: SpriteVertex) {
    if sprite_leaves_out(v) {
        discard;
    }
}
#endif
#else
#if FLAT_LIGHT || LIT
fn sprite_normal(in: SpriteIn, v: SpriteVertex, missing: vec3f) -> vec3f {
    if in.more == 0u {
        return missing;
    }
    let slot = sprite_words[in.more];
    if slot <= 1u {
        return missing;
    }
    let place = sprite_place(in, in.local);
    let texel = sprite_sample(slot, in.region, place.uv, in.across * place.scale, in.down * place.scale, (in.flags & SPRITE_CRISP) != 0u, place.whole);
    var flat = texel.xy * 2.0 - 1.0;
    let height = sqrt(saturate(1.0 - dot(flat, flat)));
    if (in.flags & SPRITE_FLIP_X) != 0u {
        flat.x = -flat.x;
    }
    if (in.flags & SPRITE_FLIP_Y) != 0u {
        flat.y = -flat.y;
    }
    let turned = (in.flags & SPRITE_TURNED) != 0u;
    let right = normalize(select(v.right, v.up, turned));
    let up = normalize(select(v.up, -v.right, turned));
    return normalize(right * flat.x + up * flat.y + sprite_back(v) * height);
}

fn sprite_back(v: SpriteVertex) -> vec3f {
    let back = normalize(cross(v.right, v.up));
    let toward = vec3f(view.world_to_view[0].z, view.world_to_view[1].z, view.world_to_view[2].z);
    let eye = select(toward, view.eye - v.world, view.view_to_clip[3].w == 0.0);
    return select(-back, back, dot(back, eye) >= 0.0);
}
#endif

#if LIT
fn sprite_lit(in: SpriteIn, v: SpriteVertex, color: vec3f, alpha: f32) -> vec3f {
    var surface = blank_surface();
    let toward = vec3f(view.world_to_view[0].z, view.world_to_view[1].z, view.world_to_view[2].z);
    surface.position = v.world;
    surface.depth = -(view.world_to_view * vec4f(v.world, 1.0)).z;
    surface.view = normalize(select(toward, view.eye - v.world, view.view_to_clip[3].w == 0.0));
    surface.face_normal = sprite_back(v);
    surface.normal = sprite_normal(in, v, surface.face_normal);
    surface.color = color;
    surface.alpha = alpha;
    surface.roughness = 0.9;
    surface.reflectance = 0.2;
    surface.occlusion = 1.0;
    surface.layers = v.row.w;
    surface.pixel = v.position.xy;
    surface.uv = in.local;
    return full_lighting(surface);
}
#endif

@fragment
fn sprite_fragment(v: SpriteVertex) -> @location(0) vec4f {
    let in = sprite_in(v);
    let found = sprite_found(in);
    var color = found.color.rgb;
    var alpha = select(found.color.a, 1.0, (in.flags & SPRITE_OPAQUE) != 0u) * sprite_clip(in);
    var glow = found.glow;
    if in.more != 0u {
        glow = max(glow, flat_float(in.more + 2u));
    }
#if MASK
    if alpha < sprite_cutoff(in) {
        discard;
    }
    alpha = 1.0;
#endif
    let own = color;
#if LIT
    color = mix(sprite_lit(in, v, color, alpha), own, saturate(glow));
#else
#if FLAT_LIGHT
    color = mix(color * flat_light(u32(light_params.tiles.y), v.world.xy, v.position.xy, sprite_normal(in, v, FLAT_PLAIN), v.row.w), own, saturate(glow));
#endif
#endif
    let cover = select(alpha, 0.0, (in.flags & SPRITE_ADD) != 0u);
    let shown = painted(scene_fog(vec4f(color * max(glow, 1.0) * alpha, cover), v.world));
#if MASK
    return shown;
#else
    return layered(shown, v.position);
#endif
}
#endif

@fragment
fn overdraw_fragment() -> @location(0) vec4f {
    return vec4f(1.0, 0.0, 0.0, 0.0);
}
