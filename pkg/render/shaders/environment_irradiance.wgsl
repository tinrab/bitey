#import bitey::equirect

struct IrradianceOut {
    harmonics: array<vec4f, 9>,
    sun: vec4f,
    sun_light: vec4f,
}

@group(0) @binding(0) var<storage, read_write> irradiance_out: IrradianceOut;
@group(0) @binding(1) var irradiance_source: texture_2d<f32>;

const IRRADIANCE_LEAST_FOCUS: f32 = 0.94;

struct IrradianceTexel {
    direction: vec3f,
    light: vec3f,
    angle: f32,
    luminance: f32,
}

fn irradiance_texel(x: u32, y: u32, size: vec2u) -> IrradianceTexel {
    let top = cos(f32(y) / f32(size.y) * EQUIRECT_PI);
    let low = cos(f32(y + 1u) / f32(size.y) * EQUIRECT_PI);
    var out: IrradianceTexel;
    out.angle = 2.0 * EQUIRECT_PI / f32(size.x) * (top - low);
    out.direction = equirect_direction((vec2f(f32(x), f32(y)) + 0.5) / vec2f(size));
    out.light = max(textureLoad(irradiance_source, vec2i(i32(x), i32(y)), 0).rgb, vec3f(0.0));
    out.luminance = dot(out.light, vec3f(0.2126, 0.7152, 0.0722));
    return out;
}

fn irradiance_basis(d: vec3f) -> array<f32, 9> {
    return array<f32, 9>(
        0.282095,
        0.488603 * d.y,
        0.488603 * d.z,
        0.488603 * d.x,
        1.092548 * d.x * d.y,
        1.092548 * d.y * d.z,
        0.315392 * (3.0 * d.z * d.z - 1.0),
        1.092548 * d.x * d.z,
        0.546274 * (d.x * d.x - d.y * d.y),
    );
}

fn irradiance_least(sums: array<vec3f, 9>, first: f32, second: f32) -> f32 {
    var kept = sums;
    var least = 1.0e30;
    for (var i = 0u; i < 48u; i++) {
        let height = 1.0 - 2.0 * (f32(i) + 0.5) / 48.0;
        let turn = f32(i) * 2.39996323;
        let span = sqrt(1.0 - height * height);
        var basis = irradiance_basis(vec3f(span * cos(turn), height, span * sin(turn)));
        var total = dot(kept[0], vec3f(0.2126, 0.7152, 0.0722)) * basis[0];
        for (var k = 1u; k < 9u; k++) {
            let share = select(0.25 * second, 2.0 / 3.0 * first, k < 4u);
            total += dot(kept[k], vec3f(0.2126, 0.7152, 0.0722)) * basis[k] * share;
        }
        least = min(least, total);
    }
    return least;
}

@compute @workgroup_size(1)
fn environment_irradiance_pass() {
    let size = textureDimensions(irradiance_source);
    var root = 0.0;
    for (var y = 0u; y < size.y; y++) {
        for (var x = 0u; x < size.x; x++) {
            let texel = irradiance_texel(x, y, size);
            root += sqrt(texel.luminance) * texel.angle;
        }
    }
    root /= 4.0 * EQUIRECT_PI;
    let bright = max(root * root * 8.0, 0.0001);
    var excess = vec3f(0.0);
    var toward = vec3f(0.0);
    var amount = 0.0;
    for (var y = 0u; y < size.y; y++) {
        for (var x = 0u; x < size.x; x++) {
            let texel = irradiance_texel(x, y, size);
            if (texel.luminance > bright) {
                let over = texel.light * (1.0 - bright / texel.luminance) * texel.angle;
                let weight = (texel.luminance - bright) * texel.angle;
                excess += over;
                toward += texel.direction * weight;
                amount += weight;
            }
        }
    }
    let focused = amount > 0.0 && length(toward) > amount * IRRADIANCE_LEAST_FOCUS;
    var sums: array<vec3f, 9>;
    for (var y = 0u; y < size.y; y++) {
        for (var x = 0u; x < size.x; x++) {
            let texel = irradiance_texel(x, y, size);
            var light = texel.light * texel.angle;
            if (focused && texel.luminance > bright) {
                light *= bright / texel.luminance;
            }
            var basis = irradiance_basis(texel.direction);
            for (var k = 0u; k < 9u; k++) {
                sums[k] += light * basis[k];
            }
        }
    }
    var first = 1.0;
    var second = 1.0;
    for (var i = 0u; i < 24u; i++) {
        if (irradiance_least(sums, first, second) >= 0.0) {
            break;
        }
        second *= 0.88;
        first *= 0.97;
    }
    irradiance_out.harmonics[0] = vec4f(sums[0] * 0.282095, 0.0);
    for (var i = 1u; i < 4u; i++) {
        irradiance_out.harmonics[i] = vec4f(sums[i] * (0.488603 * 2.0 / 3.0 * first), 0.0);
    }
    irradiance_out.harmonics[4] = vec4f(sums[4] * (1.092548 * 0.25 * second), 0.0);
    irradiance_out.harmonics[5] = vec4f(sums[5] * (1.092548 * 0.25 * second), 0.0);
    irradiance_out.harmonics[6] = vec4f(sums[6] * (0.315392 * 0.25 * second), 0.0);
    irradiance_out.harmonics[7] = vec4f(sums[7] * (1.092548 * 0.25 * second), 0.0);
    irradiance_out.harmonics[8] = vec4f(sums[8] * (0.546274 * 0.25 * second), 0.0);
    irradiance_out.sun = vec4f(0.0, 1.0, 0.0, 0.0);
    irradiance_out.sun_light = vec4f(0.0);
    if (focused) {
        irradiance_out.sun = vec4f(normalize(toward), 1.0);
        irradiance_out.sun_light = vec4f(excess / EQUIRECT_PI, 0.0);
    }
}
