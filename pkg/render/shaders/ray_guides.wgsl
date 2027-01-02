#import bitey::screen
#import bitey::octahedral

@group(0) @binding(0) var guide_held: texture_2d<f32>;
@group(0) @binding(1) var guide_shine: texture_2d<f32>;

struct GuidesOut {
    @location(0) normals: vec4f,
    @location(1) distance: vec4f,
}

const FARTHEST: f32 = 65504.0;

@fragment
fn ray_guides(in: ScreenOut) -> GuidesOut {
    let at = vec2i(in.position.xy);
    let held = textureLoad(guide_held, at, 0);
    if held.a <= 0.0 {
        return GuidesOut(vec4f(0.0), vec4f(FARTHEST));
    }
    var away = 0.0;
    if all(textureDimensions(guide_shine) == textureDimensions(guide_held)) {
        away = clamp(textureLoad(guide_shine, at, 0).a, 0.0, FARTHEST);
    }
    return GuidesOut(vec4f(octahedral(held.xy), held.z), vec4f(away));
}
