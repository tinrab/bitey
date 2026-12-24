#import bitey::rays::cache

const CACHE_AGE: u32 = 90u;
const CACHE_MOST: f32 = 96.0;

@compute @workgroup_size(64)
fn settle_cache_compute(@builtin(global_invocation_id) id: vec3u) {
    let at = id.x * CACHE_STRIDE;
    if has(RAYS_FRESH) {
        for (var k = 0u; k < CACHE_STRIDE; k += 1u) {
            atomicStore(&cache_words[at + k], 0u);
        }
        return;
    }
    if atomicLoad(&cache_words[at]) == 0u {
        return;
    }
    if ray.frame - atomicLoad(&cache_words[at + 7u]) > CACHE_AGE {
        for (var k = 0u; k < CACHE_STRIDE; k += 1u) {
            atomicStore(&cache_words[at + k], 0u);
        }
        return;
    }
    let count = f32(atomicExchange(&cache_words[at + 4u], 0u));
    let sum = vec3f(f32(atomicExchange(&cache_words[at + 1u], 0u)), f32(atomicExchange(&cache_words[at + 2u], 0u)), f32(atomicExchange(&cache_words[at + 3u], 0u)));
    let change = exp2(cache_power() - power_of(stored_before()));
    if count == 0.0 && change == 1.0 {
        return;
    }
    let a = unpack2x16float(atomicLoad(&cache_words[at + 5u]));
    let b = unpack2x16float(atomicLoad(&cache_words[at + 6u]));
    let known = min(b.y, CACHE_MOST);
    let mean = sum / (max(count, 1.0) * CACHE_SCALE);
    let mixed = min(mix(vec3f(a, b.x), mean, count / max(known + count, 1.0)) * change, vec3f(60000.0));
    atomicStore(&cache_words[at + 5u], pack2x16float(mixed.rg));
    atomicStore(&cache_words[at + 6u], pack2x16float(vec2f(mixed.b, min(known + count, CACHE_MOST))));
}
