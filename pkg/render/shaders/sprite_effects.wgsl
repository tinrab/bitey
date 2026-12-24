#if FLASH
fn sprite_surface(in: SpriteIn) -> SpriteSurface {
    var out: SpriteSurface;
    let base = sprite_texel(in, in.local) * in.tint;
    out.color = vec4f(mix(base.rgb, in.params.rgb, saturate(in.params.a)), base.a);
    out.glow = saturate(in.params.a);
    return out;
}
#endif

#if OUTLINE
fn sprite_surface(in: SpriteIn) -> SpriteSurface {
    var out: SpriteSurface;
    let base = sprite_texel(in, in.local) * in.tint;
    let width = in.others.x;
    let rings = u32(clamp(ceil(width), 1.0, 4.0));
    var edge = 0.0;
    for (var r = 1u; r <= rings; r += 1u) {
        let far = width * f32(r) / f32(rings);
        for (var i = 0u; i < 16u; i += 1u) {
            let turn = f32(i) * 0.39269908;
            edge = max(edge, sprite_near(in, vec2f(cos(turn), sin(turn)) * far).a);
        }
    }
    let line = edge * in.params.a * (1.0 - base.a);
    let alpha = base.a + line;
    out.color = vec4f((base.rgb * base.a + in.params.rgb * line) / max(alpha, 0.0001), alpha);
    return out;
}
#endif

#if GLOW
fn sprite_surface(in: SpriteIn) -> SpriteSurface {
    var out: SpriteSurface;
    let base = sprite_texel(in, in.local) * in.tint;
    let width = in.others.x;
    var sum = 0.0;
    var weight = 0.0;
    for (var i = 0u; i < 48u; i += 1u) {
        let share = (f32(i) + 0.5) / 48.0;
        let turn = f32(i) * 2.3999632;
        let kept = exp(-2.5 * share);
        sum += sprite_near(in, vec2f(cos(turn), sin(turn)) * sqrt(share) * width).a * kept;
        weight += kept;
    }
    let halo = saturate(sum / weight * 1.6) * in.params.a * (1.0 - base.a);
    let alpha = base.a + halo;
    out.color = vec4f((base.rgb * base.a + in.params.rgb * halo) / max(alpha, 0.0001), alpha);
    out.glow = halo / max(alpha, 0.0001);
    return out;
}
#endif

#if DISSOLVE
fn dissolve_hash(p: vec2f) -> f32 {
    let q = fract(p * vec2f(0.1031, 0.1127));
    let r = q + dot(q, q.yx + 33.33);
    return fract((r.x + r.y) * r.y * 7.13);
}

fn dissolve_noise(p: vec2f) -> f32 {
    let cell = floor(p);
    let t = p - cell;
    let s = t * t * (3.0 - 2.0 * t);
    let low = mix(dissolve_hash(cell), dissolve_hash(cell + vec2f(1.0, 0.0)), s.x);
    let high = mix(dissolve_hash(cell + vec2f(0.0, 1.0)), dissolve_hash(cell + vec2f(1.0, 1.0)), s.x);
    return mix(low, high, s.y);
}

fn sprite_surface(in: SpriteIn) -> SpriteSurface {
    var out: SpriteSurface;
    let base = sprite_texel(in, in.local) * in.tint;
    let texels = floor(in.local / in.texel + 0.015625);
    let grain = max(in.others.z, 0.0001);
    let noise = 0.65 * dissolve_noise(texels / grain) + 0.35 * dissolve_noise(texels / grain * 2.7 + 19.0);
    let edge = max(in.others.y, 0.0001);
    let gone = saturate(in.others.x) * (1.0 + edge);
    let left = noise - gone + edge;
    let burn = saturate(1.0 - left / edge) * in.params.a * step(0.0001, in.others.x);
    out.color = vec4f(mix(base.rgb, in.params.rgb, burn), base.a * step(gone - edge, noise) * step(in.others.x, 0.9999));
    out.glow = burn;
    return out;
}
#endif

#if PALETTE
fn sprite_surface(in: SpriteIn) -> SpriteSurface {
    var out: SpriteSurface;
    let base = sprite_texel(in, in.local);
    let size = texture_size(in.image);
    let shown = sqrt(max(base.rgb, vec3f(0.0)));
    var best = 1.0e9;
    var at = -1;
    for (var i = 0; i < i32(size.x) && i < 256; i += 1) {
        let from_ = texture_color_at(in.image, vec2f((f32(i) + 0.5) / size.x, 0.5 / size.y), 0.0);
        if from_.a < 0.5 {
            continue;
        }
        let gap = shown - sqrt(from_.rgb);
        let far = dot(gap, gap);
        if far < best {
            best = far;
            at = i;
        }
    }
    var color = base.rgb;
    if at >= 0 && best < 0.003 {
        let x = (f32(at) + 0.5) / size.x;
        let row = clamp(in.others.x, 0.0, size.y - 1.0);
        let low = texture_color_at(in.image, vec2f(x, (floor(row) + 0.5) / size.y), 0.0);
        let high = texture_color_at(in.image, vec2f(x, (min(floor(row) + 1.0, size.y - 1.0) + 0.5) / size.y), 0.0);
        color = mix(low.rgb, high.rgb, fract(row));
    }
    out.color = vec4f(color, base.a) * in.tint;
    return out;
}
#endif
