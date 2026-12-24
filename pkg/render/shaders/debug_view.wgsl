#import bitey::core
#import bitey::screen
#import bitey::output
#if SHOW_CLUSTERS
#import bitey::light
#endif

struct DebugRow {
    offset: u32,
    width: u32,
    height: u32,
    opacity: f32,
    texel: f32,
    spare_a: f32,
    spare_b: f32,
    spare_c: f32,
}

@group(3) @binding(0) var debug_depth: texture_depth_2d;
@group(3) @binding(1) var debug_picture: texture_2d<f32>;
@group(3) @binding(2) var debug_owner: texture_2d<u32>;
@group(3) @binding(3) var<uniform> debug_row: DebugRow;
@group(3) @binding(4) var<storage, read> debug_pyramid: array<f32>;

fn debug_heat(t: f32) -> vec3f {
    let x = saturate(t);
    let cold = mix(vec3f(0.01, 0.02, 0.12), vec3f(0.0, 0.45, 0.75), saturate(x * 3.0));
    let warm = mix(cold, vec3f(0.95, 0.75, 0.05), saturate(x * 3.0 - 1.0));
    return mix(warm, vec3f(0.9, 0.05, 0.02), saturate(x * 3.0 - 2.0));
}

fn debug_away(uv: vec2f, depth: f32) -> f32 {
    return -(view.world_to_view * vec4f(world_at(uv, depth), 1.0)).z;
}

@fragment
fn debug_fragment(in: ScreenOut) -> @location(0) vec4f {
    let pixel = vec2i(in.uv * vec2f(textureDimensions(debug_depth)));
    let depth = textureLoad(debug_depth, pixel, 0);
    var color = vec3f(0.0);
#if RAW_DEPTH
    return vec4f(depth, depth, depth, 1.0);
#endif
#if SHOW_NORMALS || RAW_NORMALS
    let packed = textureLoad(debug_picture, pixel, 0);
    if packed.a > 0.0 {
        color = octahedral(packed.xy) * 0.5 + 0.5;
    }
#if RAW_NORMALS
    return vec4f(color, 1.0);
#endif
#endif
#if SHOW_DEPTH
    if depth > 0.0 {
        let away = debug_away(in.uv, depth);
        color = vec3f(1.0 / (1.0 + away * 0.1));
    }
#endif
#if SHOW_ROUGHNESS
    let packed = textureLoad(debug_picture, pixel, 0);
    if packed.a > 0.0 {
        color = vec3f(packed.b);
    }
#endif
#if SHOW_MOTION
    let moved = textureLoad(debug_picture, pixel, 0).xy * view.size / 16.0;
    let speed = min(length(moved), 1.0);
    let turn = atan2(moved.y, moved.x);
    color = (0.5 + 0.5 * cos(vec3f(turn, turn - 2.0944, turn + 2.0944))) * speed;
#endif
#if SHOW_OCCLUSION
    color = vec3f(textureLoad(debug_picture, pixel, 0).r);
#endif
#if SHOW_OVERDRAW
    color = debug_heat(textureLoad(debug_picture, pixel, 0).r / 8.0);
#endif
#if SHOW_CLUSTERS
    let away = debug_away(in.uv, max(depth, 0.000001));
    let at = world_at(in.uv, max(depth, 0.000001));
    let slice = cluster_of(in.position.xy, light_depth(at));
    let cell = light_cluster(light_params.counts.y + slice);
    let stripe = 0.85 + 0.15 * f32((slice / 144u + slice % 16u + (slice / 16u) % 9u) & 1u);
    color = debug_heat(f32(cell.y) / 16.0) * stripe;
#endif
#if SHOW_BASE
    if depth > 0.0 {
        color = textureLoad(debug_picture, pixel, 0).rgb;
    }
#endif
#if SHOW_METALLIC
    if depth > 0.0 {
        color = vec3f(unpack4x8unorm(textureLoad(debug_owner, pixel, 0).y).x);
    }
#endif
#if SHOW_EMISSIVE
    if depth > 0.0 {
        color = textureLoad(debug_picture, pixel, 0).rgb / stored_exposure();
    }
#endif
#if SHOW_PYRAMID
    let size = vec2u(debug_row.width, debug_row.height);
    let place = min(vec2u(vec2f(pixel) / debug_row.texel), size - 1u);
    let far = debug_pyramid[debug_row.offset + place.y * size.x + place.x];
    if far > 0.0 {
        color = vec3f(1.0 / (1.0 + debug_away(in.uv, far) * 0.1));
    }
#endif
    return vec4f(output_color(output_linear(color)), debug_row.opacity);
}
