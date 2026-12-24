struct AirRow {
    clear: vec3f,
    clear_height: f32,
    haze: vec3f,
    haze_height: f32,
    haze_out: vec3f,
    lean: f32,
    ozone: vec3f,
    ozone_center: f32,
    ground: vec3f,
    ozone_width: f32,
    radius: f32,
    top: f32,
    kilometers: f32,
    sea_level: f32,
    sun_disk: f32,
    painted: u32,
    haze_reach: f32,
    paint_bend: f32,
    paint_top: vec3f,
    paint_haze: f32,
    paint_horizon: vec3f,
    paint_glow_sharpness: f32,
    paint_bottom: vec3f,
    spare_a: f32,
    paint_glow: vec3f,
    layer_lean: f32,
    layer: vec3f,
    layer_center: f32,
    layer_out: vec3f,
    layer_falloff: f32,
}

@group(0) @binding(1) var<uniform> air: AirRow;

const AIR_PI: f32 = 3.14159265358979;

struct AirMedium {
    clear: vec3f,
    haze: vec3f,
    layer: vec3f,
    extinction: vec3f,
}

fn air_medium(altitude: f32) -> AirMedium {
    let height = max(altitude, 0.0);
    let thin = exp(-height / air.clear_height);
    let low = exp(-height / air.haze_height);
    let ozone = max(0.0, 1.0 - abs(height - air.ozone_center) / air.ozone_width);
    var out: AirMedium;
    out.clear = air.clear * thin;
    out.haze = air.haze * low;
    let more = exp(-abs(height - air.layer_center) / air.layer_falloff);
    out.layer = air.layer * more;
    out.extinction = out.clear + air.haze_out * low + air.ozone * ozone + air.layer_out * more;
    return out;
}

fn air_to_top(radius: f32, up: f32) -> f32 {
    return max(0.0, -radius * up + sqrt(max(0.0, radius * radius * (up * up - 1.0) + air.top * air.top)));
}

fn air_to_ground(radius: f32, up: f32) -> f32 {
    let side = radius * sqrt(max(0.0, 1.0 - up * up));
    let inside = (air.radius - side) * (air.radius + side);
    if (inside < 0.0 || up >= 0.0) {
        return -1.0;
    }
    return max(0.0, -radius * up - sqrt(inside));
}

fn air_transmittance_uv(radius: f32, up: f32) -> vec2f {
    let most = sqrt(air.top * air.top - air.radius * air.radius);
    let rho = sqrt(max(0.0, radius * radius - air.radius * air.radius));
    let shortest = air.top - radius;
    let longest = rho + most;
    return vec2f((air_to_top(radius, up) - shortest) / max(longest - shortest, 0.0001), rho / most);
}

fn air_lowest() -> f32 {
    return air.radius + (air.top - air.radius) * 0.00001;
}

fn air_phase_clear(cosine: f32) -> f32 {
    return 3.0 / (16.0 * AIR_PI) * (1.0 + cosine * cosine);
}

fn air_phase_haze(cosine: f32) -> f32 {
    return air_phase_leaning(cosine, air.lean);
}

fn air_phase_layer(cosine: f32) -> f32 {
    return air_phase_leaning(cosine, air.layer_lean);
}

fn air_phase_leaning(cosine: f32, g: f32) -> f32 {
    let g2 = g * g;
    let base = max(1.0 + g2 - 2.0 * g * cosine, 0.0001);
    return 3.0 / (8.0 * AIR_PI) * (1.0 - g2) * (1.0 + cosine * cosine) / ((2.0 + g2) * base * sqrt(base));
}
