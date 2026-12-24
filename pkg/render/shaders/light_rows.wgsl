#import bitey::falloff

struct LightRow {
    position: vec3f,
    range: f32,
    color: vec3f,
    kind: u32,
    direction: vec3f,
    spot_scale: f32,
    spot_offset: f32,
    shadow: u32,
    size: f32,
    layers: u32,
}

struct LightFrame {
    right: vec3f,
    half_width: f32,
    up: vec3f,
    half_height: f32,
    picture: u32,
    narrow: f32,
    texels: f32,
    levels: f32,
}

struct LightParams {
    depth_plane: vec4f,
    tiles: vec4f,
    slices: vec4f,
    ambient: vec4f,
    counts: vec4u,
    places: vec4u,
    suns: array<vec4u, 4>,
    contact: vec4f,
}

@group(1) @binding(0) var<uniform> light_params: LightParams;
@group(1) @binding(1) var<storage, read> light_words: array<vec4u>;
@group(1) @binding(8) var<uniform> light_frames: array<LightFrame, 1024>;

const LIGHT_SUN: u32 = 0u;
const LIGHT_POINT: u32 = 1u;
const LIGHT_SPOT: u32 = 2u;
const LIGHT_RECT: u32 = 3u;
const LIGHT_KIND: u32 = 3u;
const LIGHT_CONTACT: u32 = 4u;
const LIGHT_SOFT: u32 = 8u;
const LIGHT_VOLUMETRIC: u32 = 16u;
const LIGHT_PICTURE: u32 = 32u;
const LIGHT_BAKED: u32 = 64u;
const LIGHT_FRAME_SHIFT: u32 = 8u;

struct LightCell {
    first: u32,
    lights: u32,
    decals: u32,
}

fn light_row(index: u32) -> LightRow {
    let at = index * 4u;
    let place = light_words[at];
    let look = light_words[at + 1u];
    let way = light_words[at + 2u];
    let more = light_words[at + 3u];
    var out: LightRow;
    out.position = bitcast<vec3f>(place.xyz);
    out.range = bitcast<f32>(place.w);
    out.color = bitcast<vec3f>(look.xyz);
    out.kind = look.w;
    out.direction = bitcast<vec3f>(way.xyz);
    out.spot_scale = bitcast<f32>(way.w);
    out.spot_offset = bitcast<f32>(more.x);
    out.shadow = more.y;
    out.size = bitcast<f32>(more.z);
    out.layers = more.w;
    return out;
}

fn light_layers(index: u32) -> u32 {
    return light_words[index * 4u + 3u].w;
}

fn light_cluster(index: u32) -> vec2u {
    let pair = light_words[light_params.places.x + (index >> 1u)];
    return select(pair.xy, pair.zw, (index & 1u) != 0u);
}

fn light_index(at: u32) -> u32 {
    return light_words[light_params.places.y + (at >> 2u)][at & 3u];
}

fn light_kind(row: LightRow) -> u32 {
    return row.kind & LIGHT_KIND;
}

fn light_depth(position: vec3f) -> f32 {
    return dot(light_params.depth_plane, vec4f(position, 1.0));
}

fn cluster_of(pixel: vec2f, depth: f32) -> u32 {
    let tile = vec2u(clamp(pixel * light_params.tiles.zw, vec2f(0.0), vec2f(15.0, 8.0)));
    let along = select(depth, log(max(depth, 0.000001)), light_params.slices.z > 0.5);
    let slice = u32(clamp(along * light_params.slices.x + light_params.slices.y, 0.0, 23.0));
    return (slice * 9u + tile.y) * 16u + tile.x;
}

fn light_cell(pixel: vec2f, depth: f32) -> LightCell {
    let cell = light_cluster(light_params.counts.y + cluster_of(pixel, depth));
    return LightCell(cell.x, cell.y & 0xffffu, cell.y >> 16u);
}
