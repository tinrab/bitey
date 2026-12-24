#import bitey::screen
#import bitey::effect

@group(0) @binding(2) var<uniform> gather_size: vec4u;
@group(0) @binding(1) var<storage, read> gather_sums: array<vec4f>;

@fragment
fn gather_fragment(in: ScreenOut) -> @location(0) vec4f {
    let at = min(vec2u(in.position.xy), gather_size.xy - 1u);
    let sum = gather_sums[at.y * gather_size.x + at.x];
    return vec4f(min(sum.rgb * effect_stored(), vec3f(60000.0)), saturate(sum.a));
}
