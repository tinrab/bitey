#import bitey::screen
#import bitey::effect

@group(0) @binding(1) var join_depth: texture_depth_2d;
@group(0) @binding(2) var<storage, read> join_heads: array<u32>;
@group(0) @binding(3) var<storage, read> join_nodes: array<u32>;

const JOIN_MOST: u32 = 24u;

fn join_color(word: u32) -> vec3f {
    let parts = vec3f(vec3u(word & 511u, (word >> 9u) & 511u, (word >> 18u) & 511u)) / 511.0;
    return parts * exp2(f32(word >> 27u) - 15.0);
}

@fragment
fn layers_join(in: ScreenOut) -> @location(0) vec4f {
    let pixel = vec2u(in.position.xy);
    var node = join_heads[1u + pixel.y * u32(effect.size.x) + pixel.x];
    if node == 0u {
        discard;
    }
    let wall = textureLoad(join_depth, vec2i(pixel), 0);
    var nodes: array<u32, JOIN_MOST>;
    var depths: array<f32, JOIN_MOST>;
    var count = 0u;
    for (var k = 0u; k < 256u && node != 0u; k += 1u) {
        let depth = bitcast<f32>(join_nodes[node * 3u + 1u]);
        let next = join_nodes[node * 3u + 2u] & 0xFFFFFFu;
        if depth >= wall {
            var at = count;
            if count == JOIN_MOST {
                at = JOIN_MOST;
                if depth > depths[0] {
                    for (var i = 1u; i < JOIN_MOST; i += 1u) {
                        nodes[i - 1u] = nodes[i];
                        depths[i - 1u] = depths[i];
                    }
                    at = JOIN_MOST - 1u;
                }
            } else {
                count += 1u;
            }
            if at < JOIN_MOST {
                while at > 0u && depths[at - 1u] > depth {
                    nodes[at] = nodes[at - 1u];
                    depths[at] = depths[at - 1u];
                    at -= 1u;
                }
                nodes[at] = node;
                depths[at] = depth;
            }
        }
        node = next;
    }
    var color = vec3f(0.0);
    var clear = 1.0;
    for (var k = 0u; k < count; k += 1u) {
        let at = nodes[k] * 3u;
        let cover = f32(join_nodes[at + 2u] >> 24u) / 255.0;
        color = color * (1.0 - cover) + join_color(join_nodes[at]);
        clear *= 1.0 - cover;
    }
    return vec4f(color, 1.0 - clear);
}
