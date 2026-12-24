#import bitey::core
#import bitey::scene_fog
#import bitey::color_spaces
#import bitey::layers
#import bitey::flat_words
#if FLAT_LIGHT
#import bitey::light
#import bitey::flat_light
#endif

struct TileRow {
    x: vec4f,
    y: vec4f,
    z: vec4f,
    color: vec4f,
    sheet: vec4f,
    tile: vec4f,
    axes: vec4f,
    odd: vec4f,
    picture: vec4f,
    image: u32,
    words: u32,
    columns: u32,
    flags: u32,
    colors: u32,
    motion: u32,
    normals: u32,
    clip: u32,
    glow: f32,
    layers: u32,
}

@group(3) @binding(1) var<storage, read> tile_words: array<u32>;

fn tile_row(index: u32) -> TileRow {
    let at = index * 48u;
    var row: TileRow;
    row.x = flat_four(at);
    row.y = flat_four(at + 4u);
    row.z = flat_four(at + 8u);
    row.color = flat_four(at + 12u);
    row.sheet = flat_four(at + 16u);
    row.tile = flat_four(at + 20u);
    row.axes = flat_four(at + 24u);
    row.odd = flat_four(at + 28u);
    row.picture = flat_four(at + 32u);
    row.image = sprite_words[at + 36u];
    row.words = sprite_words[at + 37u];
    row.columns = sprite_words[at + 38u];
    row.flags = sprite_words[at + 39u];
    row.colors = sprite_words[at + 40u];
    row.motion = sprite_words[at + 41u];
    row.normals = sprite_words[at + 42u];
    row.clip = sprite_words[at + 43u];
    row.glow = flat_float(at + 44u);
    row.layers = sprite_words[at + 45u];
    return row;
}

const TILE_SIDE: f32 = 32.0;
const TILE_CRISP: u32 = 4u;
const TILE_DIAGONAL: u32 = 16u;
const TILE_COLUMNS: u32 = 32u;
const TILE_HEX: u32 = 64u;
const TILE_NONE: u32 = 0xffffffffu;
const TILE_INDEX: u32 = 0x0fffffffu;
const TILE_ROW: u32 = 0x00ffffffu;
const TILE_WHOLE: u32 = 127u;

fn tile_now(motion: u32, index: u32) -> u32 {
    let page = (index - 1u) >> 10u;
    if motion == TILE_NONE || page >= 1024u {
        return index;
    }
    let at = tile_words[motion + page];
    if at == TILE_NONE {
        return index;
    }
    let frame = tile_words[at + ((index - 1u) & 1023u)];
    return select(frame, index, frame == 0u);
}

fn tile_color(row: TileRow, cell: u32) -> vec4f {
    if row.colors == TILE_NONE {
        return row.color;
    }
    let own = unpack4x8unorm(tile_words[row.colors + cell]);
    return row.color * vec4f(to_linear(own.rgb), own.a);
}

fn tile_sixths(row: TileRow, word: u32, at: vec2f) -> vec2f {
    let turns = ((word >> 29u) & 1u) + ((word >> 28u) & 1u) * 2u;
    let angle = f32(turns) * 1.0471975512;
    let shape = select(vec2f(0.8660254038, 1.0), vec2f(1.0, 0.8660254038), (row.flags & TILE_COLUMNS) != 0u);
    let p = (at - 0.5) * shape;
    return vec2f(p.x * cos(angle) + p.y * sin(angle), p.y * cos(angle) - p.x * sin(angle)) / shape + 0.5;
}

struct TilePlace {
    uv: vec2f,
    seen: f32,
    part: vec4f,
    texel: vec2f,
    reach: vec2f,
}

fn tile_place(row: TileRow, word: u32, place: vec2f, across: vec2f, down: vec2f) -> TilePlace {
    let index = tile_now(row.motion, word & TILE_INDEX) - 1u;
    var at = vec2f(place.x, 1.0 - place.y);
    var reach = abs(across) + abs(down);
    if (row.flags & TILE_HEX) != 0u && (word & 0x30000000u) != 0u {
        at = tile_sixths(row, word, at);
        if any(at < vec2f(0.0)) || any(at > vec2f(1.0)) {
            return TilePlace();
        }
    }
    if (word & 0x80000000u) != 0u {
        at.x = 1.0 - at.x;
    }
    if (word & 0x40000000u) != 0u {
        at.y = 1.0 - at.y;
    }
    if (row.flags & TILE_HEX) == 0u && (word & 0x20000000u) != 0u {
        at = at.yx;
        reach = reach.yx;
    }
    let size = row.sheet.xy;
    let extent = row.sheet.zw;
    let origin = row.tile.xy + vec2f(f32(index % row.columns), f32(index / row.columns)) * (extent + row.tile.zw);
    let pixel = clamp(at * extent, vec2f(0.5), extent - 0.5);
    let texel = origin + clamp(at * extent, vec2f(0.0), extent);
    return TilePlace((origin + pixel) / size, 1.0, vec4f(origin, origin + extent) / size.xyxy, texel, select(reach * extent, vec2f(1.0), pixel_snaps()));
}

fn tile_picture(row: TileRow, slot: u32, found: TilePlace, across: vec2f, down: vec2f) -> vec4f {
    if (row.flags & TILE_CRISP) != 0u && max(found.reach.x, found.reach.y) < 1.01 {
        return texture_color_texels(slot, found.texel, found.part.xy * row.sheet.xy, found.part.zw * row.sheet.xy, found.reach);
    }
    return texture_color_part(slot, found.uv, found.part, across, down);
}

#if FLAT_LIGHT
fn tile_normal(row: TileRow, word: u32, found: TilePlace, across: vec2f, down: vec2f) -> vec3f {
    if row.normals <= 1u {
        return FLAT_PLAIN;
    }
    let tilt = tile_picture(row, row.normals, found, across, down).xy * 2.0 - 1.0;
    let height = sqrt(saturate(1.0 - dot(tilt, tilt)));
    var way = vec2f(tilt.x, -tilt.y);
    if (row.flags & TILE_HEX) == 0u && (word & 0x20000000u) != 0u {
        way = way.yx;
    }
    if (word & 0x80000000u) != 0u {
        way.x = -way.x;
    }
    if (word & 0x40000000u) != 0u {
        way.y = -way.y;
    }
    if (row.flags & TILE_HEX) != 0u {
        let angle = f32(((word >> 29u) & 1u) + ((word >> 28u) & 1u) * 2u) * 1.0471975512;
        way = vec2f(way.x * cos(angle) - way.y * sin(angle), way.y * cos(angle) + way.x * sin(angle));
    }
    let right = normalize(vec2f(row.x.x, row.y.x));
    let up = normalize(vec2f(row.x.y, row.y.y));
    return vec3f(right * way.x - up * way.y, height);
}
#endif

fn tile_shown(row: TileRow, word: u32, place: vec2f, across: vec2f, down: vec2f, tint: vec4f, world: vec3f, pixel: vec2f, step: f32) -> vec4f {
    let found = tile_place(row, word, place, across, down);
    let share = row.sheet.zw / row.sheet.xy;
    let texel = tile_picture(row, row.image, found, across * share, down * share) * tint;
    var color = texel.rgb;
    var alpha = texel.a * found.seen;
    if row.clip != 0u {
        alpha *= clip_share(row.clip, world.xy, step);
    }
#if FLAT_LIGHT
    let normal = tile_normal(row, word, found, across * share, down * share);
    color = mix(color * flat_light(u32(light_params.tiles.y), world.xy, pixel, normal, row.layers), color, saturate(row.glow));
#endif
    return painted(scene_fog(vec4f(color * max(row.glow, 1.0) * alpha, alpha), world));
}

fn tile_corner(vertex: u32) -> vec2f {
    return vec2f(f32((0x32u >> vertex) & 1u), f32((0x2Cu >> vertex) & 1u));
}

fn tile_world(row: TileRow, at: vec2f) -> vec3f {
    let local = vec4f(at, 0.0, 1.0);
    return vec3f(dot(row.x, local), dot(row.y, local), dot(row.z, local));
}

fn tile_clip(row: TileRow, world: vec3f) -> vec4f {
    let clip = view.world_to_clip * vec4f(world, 1.0);
    if !pixel_snaps() {
        return clip;
    }
    return clip + pixel_shift(view.world_to_clip * vec4f(row.x.w, row.y.w, row.z.w, 1.0));
}

struct TileVertex {
    @builtin(position) position: vec4f,
    @location(0) cell: vec2f,
    @location(1) @interpolate(flat) row: u32,
    @location(4) world: vec3f,
#if CELLS
    @location(2) @interpolate(flat) word: u32,
    @location(3) @interpolate(flat) color: vec4f,
#endif
}

#if CELLS
fn tile_cell(row: TileRow, strip: u32, k: u32) -> vec2u {
    if strip == TILE_WHOLE {
        return vec2u(k & 31u, k >> 5u);
    }
    if (row.flags & TILE_DIAGONAL) != 0u {
        let x = select(0u, strip - 31u, strip > 31u) + k;
        return vec2u(x, strip - x);
    }
    if (row.flags & TILE_COLUMNS) != 0u {
        return vec2u(k * 2u + (strip & 1u), strip >> 1u);
    }
    return vec2u(k, strip);
}

@vertex
fn tile_vertex(@builtin(vertex_index) vertex: u32, @builtin(instance_index) instance: u32) -> TileVertex {
    let pick = sprite_words[instance];
    let index = pick & TILE_ROW;
    let row = tile_row(index);
    var out: TileVertex;
    out.position = vec4f(0.0, 0.0, 0.0, 1.0);
    out.row = index;
    let at = tile_cell(row, (pick >> 24u) & 127u, vertex / 6u);
    if at.x > 31u || at.y > 31u {
        return out;
    }
    let cell = at.y * 32u + at.x;
    let word = tile_words[row.words + cell];
    if (word & TILE_INDEX) == 0u {
        return out;
    }
    let corner = tile_corner(vertex % 6u);
    var place = row.axes.xy * f32(at.x) + row.axes.zw * f32(at.y);
    place += row.odd.xy * f32(at.y & 1u) + row.odd.zw * f32(at.x & 1u);
    out.world = tile_world(row, place + row.picture.xy + corner * row.picture.zw);
    out.position = tile_clip(row, out.world);
    out.cell = corner;
    out.word = word;
    out.color = tile_color(row, cell);
    return out;
}

@fragment
fn tile_fragment(in: TileVertex) -> @location(0) vec4f {
    let step = max(length(dpdx(in.world.xy)), 0.000001);
    return layered(tile_shown(tile_row(in.row), in.word, in.cell, dpdx(in.cell), dpdy(in.cell), in.color, in.world, in.position.xy, step), in.position);
}
#else
@vertex
fn tile_vertex(@builtin(vertex_index) vertex: u32, @builtin(instance_index) instance: u32) -> TileVertex {
    let index = sprite_words[instance] & TILE_ROW;
    let corner = tile_corner(vertex);
    var out: TileVertex;
    let row = tile_row(index);
    out.world = tile_world(row, corner);
    out.position = tile_clip(row, out.world);
    out.cell = corner * TILE_SIDE;
    out.row = index;
    return out;
}

@fragment
fn tile_fragment(in: TileVertex) -> @location(0) vec4f {
    let row = tile_row(in.row);
    let across = dpdx(in.cell);
    let down = dpdy(in.cell);
    let step = max(length(dpdx(in.world.xy)), 0.000001);
    let inside = clamp(in.cell, vec2f(0.0), vec2f(TILE_SIDE - 0.001));
    let tile = floor(inside);
    let cell = u32(tile.y) * 32u + u32(tile.x);
    let word = tile_words[row.words + cell];
    if (word & TILE_INDEX) == 0u {
        discard;
    }
    return layered(tile_shown(row, word, inside - tile, across, down, tile_color(row, cell), in.world, in.position.xy, step), in.position);
}
#endif

@fragment
fn overdraw_fragment() -> @location(0) vec4f {
    return vec4f(1.0, 0.0, 0.0, 0.0);
}
