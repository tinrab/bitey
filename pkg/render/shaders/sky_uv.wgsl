#import bitey::air

fn sky_dip(radius: f32) -> f32 {
    return acos(clamp(air.radius / radius, 0.0, 1.0));
}

fn sky_basis(sun: vec3f) -> vec2f {
    let flat_ = sun.xz;
    let span = length(flat_);
    return select(flat_ / max(span, 0.00001), vec2f(1.0, 0.0), span < 0.00001);
}

fn sky_direction(uv: vec2f, radius: f32, sun: vec3f) -> vec3f {
    let dip = sky_dip(radius);
    let part = uv.y * 2.0 - 1.0;
    let bent = part * part;
    let height = select(-bent * (AIR_PI * 0.5 - dip) - dip, bent * (AIR_PI * 0.5 + dip) - dip, part >= 0.0);
    let cosine = 1.0 - 2.0 * uv.x * uv.x;
    let sine = sqrt(max(0.0, 1.0 - cosine * cosine));
    let toward = sky_basis(sun);
    let side = vec2f(-toward.y, toward.x);
    let flat_ = (toward * cosine + side * sine) * cos(height);
    return vec3f(flat_.x, sin(height), flat_.y);
}

fn sky_uv(direction: vec3f, radius: f32, sun: vec3f) -> vec2f {
    let dip = sky_dip(radius);
    let above = asin(clamp(direction.y, -1.0, 1.0)) + dip;
    let bent = select(sqrt(clamp(-above / (AIR_PI * 0.5 - dip), 0.0, 1.0)) * -1.0, sqrt(clamp(above / (AIR_PI * 0.5 + dip), 0.0, 1.0)), above >= 0.0);
    let flat_ = direction.xz;
    let span = max(length(flat_), 0.00001);
    let cosine = clamp(dot(flat_ / span, sky_basis(sun)), -1.0, 1.0);
    return vec2f(sqrt(0.5 - 0.5 * cosine), bent * 0.5 + 0.5);
}
