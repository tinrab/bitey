#import bitey::turn
#import bitey::light_rows
#import bitey::environment

struct ProbeRow {
    harmonics: array<vec4f, 9>,
    sun: vec4f,
    sun_light: vec4f,
    box_x: vec4f,
    box_y: vec4f,
    box_z: vec4f,
    half_size: vec3f,
    diffuse: f32,
    walls: vec3f,
    strength: f32,
    eye: vec3f,
    layer: f32,
    turn: vec4f,
    fade: vec3f,
    spare: array<vec4f, 13>,
}

struct LightVolumeRow {
    box_x: vec4f,
    box_y: vec4f,
    box_z: vec4f,
    half_size: vec3f,
    fade: f32,
    low: vec3f,
    strength: f32,
    cells: vec3f,
    spare: f32,
}

#if BOUND
@group(2) @binding(6) var<uniform> probe_rows: array<ProbeRow, 128>;
@group(2) @binding(8) var<uniform> baked_rows: array<vec4f, 4096>;
#else
@group(2) @binding(6) var<storage, read> probe_rows: array<ProbeRow>;
@group(2) @binding(8) var<storage, read> baked_rows: array<vec4f>;
#endif
@group(2) @binding(7) var probe_cubes: texture_cube_array<f32>;
@group(2) @binding(9) var light_volumes: texture_3d<f32>;

const BAKED_MAP: u32 = 16u;
const VOLUME_CODE: u32 = 0x80000000u;

fn boxed(x: vec4f, y: vec4f, z: vec4f, position: vec3f) -> vec3f {
    let at = vec4f(position, 1.0);
    return vec3f(dot(x, at), dot(y, at), dot(z, at));
}

fn box_share(p: vec3f, half_size: vec3f, fade: vec3f) -> f32 {
    let inside = saturate((half_size - abs(p)) / max(fade, vec3f(0.0001)));
    return inside.x * inside.y * inside.z;
}

fn probe_share(index: u32, position: vec3f) -> f32 {
    let p = boxed(probe_rows[index].box_x, probe_rows[index].box_y, probe_rows[index].box_z, position);
    return box_share(p, probe_rows[index].half_size, probe_rows[index].fade);
}

fn probe_irradiance(index: u32, normal: vec3f) -> vec3f {
    let x = probe_rows[index].box_x.xyz;
    let y = probe_rows[index].box_y.xyz;
    let z = probe_rows[index].box_z.xyz;
    let d = turned(probe_rows[index].turn, vec3f(dot(x, normal), dot(y, normal), dot(z, normal)));
    let from_row = u32(probe_rows[index].layer);
    var sum = probe_rows[from_row].harmonics[0].rgb;
    sum += probe_rows[from_row].harmonics[1].rgb * d.y;
    sum += probe_rows[from_row].harmonics[2].rgb * d.z;
    sum += probe_rows[from_row].harmonics[3].rgb * d.x;
    sum += probe_rows[from_row].harmonics[4].rgb * (d.x * d.y);
    sum += probe_rows[from_row].harmonics[5].rgb * (d.y * d.z);
    sum += probe_rows[from_row].harmonics[6].rgb * (3.0 * d.z * d.z - 1.0);
    sum += probe_rows[from_row].harmonics[7].rgb * (d.x * d.z);
    sum += probe_rows[from_row].harmonics[8].rgb * (d.x * d.x - d.y * d.y);
    sum = max(sum, vec3f(0.0)) + probe_rows[from_row].sun_light.rgb * max(dot(d, probe_rows[from_row].sun.xyz), 0.0);
    return sum * probe_rows[index].strength;
}

fn probe_reflection(index: u32, position: vec3f, direction: vec3f, roughness: f32) -> vec3f {
    let row_x = probe_rows[index].box_x;
    let row_y = probe_rows[index].box_y;
    let row_z = probe_rows[index].box_z;
    var way = vec3f(dot(row_x.xyz, direction), dot(row_y.xyz, direction), dot(row_z.xyz, direction));
    let walls = probe_rows[index].walls;
    if walls.x > 0.0 {
        let p = boxed(row_x, row_y, row_z, position);
        let slope = select(way, vec3f(0.00001), abs(way) < vec3f(0.00001));
        let ends = (sign(slope) * walls - p) / slope;
        let away = max(min(ends.x, min(ends.y, ends.z)), 0.0);
        way = p + way * away - probe_rows[index].eye;
    }
    way = turned(probe_rows[index].turn, way);
    let level = sqrt(clamp(roughness, 0.0, 1.0)) * f32(textureNumLevels(probe_cubes) - 1u);
    let seen = textureSampleLevel(probe_cubes, environment_sampler, vec3f(way.x, way.y, -way.z), u32(probe_rows[index].layer), level).rgb;
    return seen * probe_rows[index].strength;
}

fn light_volume_row(at: u32) -> LightVolumeRow {
    var out: LightVolumeRow;
    out.box_x = baked_rows[at];
    out.box_y = baked_rows[at + 1u];
    out.box_z = baked_rows[at + 2u];
    out.half_size = baked_rows[at + 3u].xyz;
    out.fade = baked_rows[at + 3u].w;
    out.low = baked_rows[at + 4u].xyz;
    out.strength = baked_rows[at + 4u].w;
    out.cells = baked_rows[at + 5u].xyz;
    return out;
}

fn volume_irradiance(row: LightVolumeRow, p: vec3f, normal: vec3f) -> vec3f {
    let n = vec3f(dot(row.box_x.xyz, normal), dot(row.box_y.xyz, normal), dot(row.box_z.xyz, normal));
    let share = n * n;
    let spot = clamp((p / row.half_size * 0.5 + 0.5) * row.cells, vec3f(0.5), row.cells - 0.5);
    let size = vec3f(textureDimensions(light_volumes));
    let step = vec3f(0.0, 0.0, row.cells.z);
    let side = select(vec3f(0.0), vec3f(1.0), n < vec3f(0.0)) + vec3f(0.0, 2.0, 4.0);
    let x = textureSampleLevel(light_volumes, environment_sampler, (row.low + spot + step * side.x) / size, 0.0).rgb;
    let y = textureSampleLevel(light_volumes, environment_sampler, (row.low + spot + step * side.y) / size, 0.0).rgb;
    let z = textureSampleLevel(light_volumes, environment_sampler, (row.low + spot + step * side.z) / size, 0.0).rgb;
    return (x * share.x + y * share.y + z * share.z) * row.strength;
}

fn map_texel(slot: u32, uv: vec2f, packed: u32) -> vec3f {
    if packed == 0u {
        return texture_color_at(slot, uv, 0.0).rgb;
    }
    let size = vec2f(vec2u(packed & 0xffffu, packed >> 16u));
    let spot = uv * size - 0.5;
    let base = floor(spot);
    let f = spot - base;
    let a = f * f;
    let b = a * f;
    let w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
    let w1 = (4.0 - 6.0 * a + 3.0 * b) / 6.0;
    let w3 = b / 6.0;
    let g0 = w0 + w1;
    let g1 = 1.0 - g0;
    let low = (base - 0.5 + w1 / g0) / size;
    let high = (base + 1.5 + w3 / g1) / size;
    return (texture_color_at(slot, low, 0.0).rgb * g0.x + texture_color_at(slot, vec2f(high.x, low.y), 0.0).rgb * g1.x) * g0.y
        + (texture_color_at(slot, vec2f(low.x, high.y), 0.0).rgb * g0.x + texture_color_at(slot, high, 0.0).rgb * g1.x) * g1.y;
}

fn baked_light(instance: u32, uv2: vec2f) -> vec4f {
    let map = instances[instance].flags >> BAKED_MAP;
    if map == 0u {
        return vec4f(0.0);
    }
    let rect = baked_rows[(map - 1u) * 2u];
    let look = baked_rows[(map - 1u) * 2u + 1u];
    let light = map_texel(bitcast<u32>(look.x), mix(rect.xy, rect.zw, uv2), bitcast<u32>(look.z));
    return vec4f(light * look.y, 1.0);
}
