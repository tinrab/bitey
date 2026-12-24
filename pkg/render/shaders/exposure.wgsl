#import bitey::color_spaces

struct ExposureRow {
    least: f32,
    most: f32,
    dark_cut: f32,
    bright_cut: f32,
    brighter: f32,
    darker: f32,
    grey: f32,
    fresh: f32,
    darkest: vec2f,
    dark: vec2f,
    bright: vec2f,
    brightest: vec2f,
    space: u32,
    exposure: f32,
    spare_a: u32,
    spare_b: u32,
}

@group(0) @binding(0) var<uniform> exposure: ExposureRow;
@group(0) @binding(1) var exposure_picture: texture_2d<f32>;
@group(0) @binding(2) var exposure_mask: texture_2d<f32>;
@group(0) @binding(3) var exposure_sampler: sampler;
@group(0) @binding(4) var<storage, read_write> exposure_bins: array<atomic<u32>, 192>;
@group(0) @binding(5) var<storage, read_write> exposure_state: array<vec4f, 2>;

const EXPOSURE_LOWEST: f32 = -16.0;
const EXPOSURE_BIN: f32 = 0.25;

fn exposure_stored() -> f32 {
    if exposure.space != 0u {
        return 1.0;
    }
    return max(exposure.exposure * exposure_state[0].x, 0.0000000001);
}

fn exposure_between(low: vec2f, high: vec2f, seen: f32) -> f32 {
    return mix(low.y, high.y, saturate((seen - low.x) / max(high.x - low.x, 0.0001)));
}

fn exposure_corrected(seen: f32) -> f32 {
    if seen < exposure.dark.x {
        return exposure_between(exposure.darkest, exposure.dark, seen);
    }
    if seen < exposure.bright.x {
        return exposure_between(exposure.dark, exposure.bright, seen);
    }
    return exposure_between(exposure.bright, exposure.brightest, seen);
}

@compute @workgroup_size(8, 8)
fn exposure_measure(@builtin(global_invocation_id) id: vec3u) {
    let size = vec2f(textureDimensions(exposure_picture));
    let uv = (vec2f(id.xy) * 2.0 + 1.0) / size;
    if any(uv >= vec2f(1.0)) {
        return;
    }
    var color = textureSampleLevel(exposure_picture, exposure_sampler, uv, 0.0).rgb;
    if exposure.space == 1u {
        color = to_linear(color);
    }
    if exposure.space == 2u {
        color = from_oklab(color);
    }
    let bright = dot(min(max(color, vec3f(0.0)), vec3f(64000.0)), vec3f(0.2126, 0.7152, 0.0722)) / exposure_stored();
    let share = textureSampleLevel(exposure_mask, exposure_sampler, uv, 0.0).r;
    let bin = clamp((log2(max(bright, 0.000001)) - EXPOSURE_LOWEST) / EXPOSURE_BIN, 0.0, 191.0);
    atomicAdd(&exposure_bins[u32(bin)], u32(saturate(share) * 64.0 + 0.5));
}

@compute @workgroup_size(1)
fn exposure_adapt() {
    var counts: array<f32, 192>;
    var total = 0.0;
    for (var k = 0u; k < 192u; k += 1u) {
        counts[k] = f32(atomicExchange(&exposure_bins[k], 0u));
        total += counts[k];
    }
    var dark = total * saturate(exposure.dark_cut);
    var bright = total * saturate(1.0 - exposure.bright_cut);
    if bright <= dark {
        let middle = (dark + bright) * 0.5;
        dark = max(middle - total * 0.01, 0.0);
        bright = min(middle + total * 0.01, total);
    }
    var sum = 0.0;
    var weight = 0.0;
    var passed = 0.0;
    for (var k = 0u; k < 192u; k += 1u) {
        let kept = max(min(passed + counts[k], bright) - max(passed, dark), 0.0);
        sum += kept * (EXPOSURE_LOWEST + (f32(k) + 0.5) * EXPOSURE_BIN);
        weight += kept;
        passed += counts[k];
    }
    let now = exposure_state[0].y;
    var goal = now;
    if weight > 0.0 {
        let seen = sum / weight;
        goal = clamp(log2(max(exposure.grey, 0.0001)) - seen + exposure_corrected(seen), min(exposure.least, exposure.most), max(exposure.least, exposure.most));
    }
    let speed = select(exposure.darker, exposure.brighter, goal > now);
    let first = exposure.fresh > 0.5 || exposure_state[0].z < 0.5;
    let next = select(mix(goal, now, exp(-max(speed, 0.0))), goal, first);
    exposure_state[1].x = exposure_stored();
    exposure_state[0] = vec4f(exp2(next), next, 1.0, goal);
}
