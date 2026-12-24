#import bitey::rays::pixel

@group(2) @binding(5) var<storage, read_write> cache_words: array<atomic<u32>>;

const CACHE_CELLS: u32 = 262144u;
const CACHE_STRIDE: u32 = 8u;
const CACHE_TRIES: u32 = 8u;
const CACHE_SCALE: f32 = 4096.0;
const CACHE_STOPS: f32 = 4.0;

struct CacheKey {
    place: u32,
    check: u32,
}

fn power_of(factor: f32) -> f32 {
    return round(log2(factor) / CACHE_STOPS) * CACHE_STOPS;
}

fn cache_power() -> f32 {
    return power_of(stored_exposure());
}

fn cache_key(position: vec3f, normal: vec3f) -> CacheKey {
    let away = distance(position, view.eye);
    let level = u32(clamp(floor(log2(max(away * 0.1, 1.0))), 0.0, 15.0));
    let size = ray.cell * exp2(f32(level));
    let cell = vec3i(floor(whole_position(position) / size));
    let strong = abs(normal);
    var side = select(4u, 5u, normal.z < 0.0);
    if strong.x > strong.y && strong.x > strong.z {
        side = select(0u, 1u, normal.x < 0.0);
    } else if strong.y > strong.z {
        side = select(2u, 3u, normal.y < 0.0);
    }
    let words = bitcast<vec3u>(cell);
    let more = level * 8u + side;
    let a = mixed_bits(words.x + mixed_bits(words.y + mixed_bits(words.z + mixed_bits(more))));
    let b = mixed_bits(words.z ^ mixed_bits(words.x ^ mixed_bits(words.y ^ mixed_bits(more + 977u))));
    return CacheKey(a % CACHE_CELLS, max(b, 1u));
}

fn cache_spot(position: vec3f, normal: vec3f) -> vec3f {
    let away = distance(position, view.eye);
    let size = ray.cell * exp2(clamp(floor(log2(max(away * 0.1, 1.0))), 0.0, 15.0));
    let shift = (luck_pair() - 0.5) * size;
    return position + axes_of(normal) * vec3f(shift, size * 0.05);
}

fn cache_read(position: vec3f, normal: vec3f) -> vec4f {
    let key = cache_key(cache_spot(position, normal), normal);
    for (var k = 0u; k < CACHE_TRIES; k += 1u) {
        let at = ((key.place + k) % CACHE_CELLS) * CACHE_STRIDE;
        if atomicLoad(&cache_words[at]) == key.check {
            atomicStore(&cache_words[at + 7u], ray.frame);
            let a = unpack2x16float(atomicLoad(&cache_words[at + 5u]));
            let b = unpack2x16float(atomicLoad(&cache_words[at + 6u]));
            return vec4f(vec3f(a, b.x) * exp2(-cache_power()), b.y);
        }
    }
    return vec4f(0.0);
}

fn cache_add(position: vec3f, normal: vec3f, light: vec3f) {
    let key = cache_key(cache_spot(position, normal), normal);
    for (var k = 0u; k < CACHE_TRIES; k += 1u) {
        let at = ((key.place + k) % CACHE_CELLS) * CACHE_STRIDE;
        var now = atomicLoad(&cache_words[at]);
        if now == 0u {
            let turn = atomicCompareExchangeWeak(&cache_words[at], 0u, key.check);
            now = select(turn.old_value, key.check, turn.exchanged);
        }
        if now != key.check {
            continue;
        }
        let words = vec3u(clamp(light * exp2(cache_power()), vec3f(0.0), vec3f(512.0)) * CACHE_SCALE + luck_next());
        atomicAdd(&cache_words[at + 1u], words.r);
        atomicAdd(&cache_words[at + 2u], words.g);
        atomicAdd(&cache_words[at + 3u], words.b);
        atomicAdd(&cache_words[at + 4u], 1u);
        atomicStore(&cache_words[at + 7u], ray.frame);
        return;
    }
}
