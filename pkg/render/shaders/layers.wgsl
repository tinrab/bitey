#if ORDERLESS
#if BOUND
@group(0) @binding(22) var<storage, read_write> layer_heads: array<atomic<u32>>;
@group(0) @binding(23) var<storage, read_write> layer_nodes: array<u32>;
#else
@group(0) @binding(12) var<storage, read_write> layer_heads: array<atomic<u32>>;
@group(0) @binding(13) var<storage, read_write> layer_nodes: array<u32>;
#endif

fn layered(color: vec4f, position: vec4f) -> vec4f {
    let cover = saturate(color.a);
    let peak = max(max(color.r, color.g), color.b);
    if (cover <= 0.0 && peak <= 0.0) || cover < view.least_cover {
        return vec4f(0.0);
    }
    let room = (arrayLength(&layer_nodes)) / 3u;
    let node = atomicAdd(&layer_heads[0], 1u) + 1u;
    if node >= room || node >= 0x1000000u {
        return color;
    }
    let pixel = vec2u(position.xy);
    let head = 1u + pixel.y * u32(view.size.x) + pixel.x;
    if head >= arrayLength(&layer_heads) {
        return color;
    }
    let next = atomicExchange(&layer_heads[head], node);
    layer_nodes[node * 3u] = layer_pack(max(color.rgb, vec3f(0.0)));
    layer_nodes[node * 3u + 1u] = bitcast<u32>(position.z);
    layer_nodes[node * 3u + 2u] = next | (u32(cover * 255.0 + 0.5) << 24u);
    return vec4f(0.0);
}

fn layer_pack(color: vec3f) -> u32 {
    let most = min(max(max(color.r, color.g), color.b), 65000.0);
    if most <= 0.00001 {
        return 0u;
    }
    let power = clamp(ceil(log2(most)), -15.0, 16.0);
    let parts = vec3u(clamp(round(color / exp2(power) * 511.0), vec3f(0.0), vec3f(511.0)));
    return parts.x | (parts.y << 9u) | (parts.z << 18u) | (u32(power + 15.0) << 27u);
}
#else
fn layered(color: vec4f, position: vec4f) -> vec4f {
    return color;
}
#endif
