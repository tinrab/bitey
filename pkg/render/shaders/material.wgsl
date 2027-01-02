#import bitey::core
#import bitey::pbr
#import bitey::material_types
#if !DEPTH
#import bitey::material_light
#import bitey::flat_light
#import bitey::decal
#import bitey::scene_fog
#import bitey::layers
#endif

#if EDGES
#import bitey::wire
#endif
#if NORMALS || MOTION
#import bitey::prepass
#endif
#if SURFACES || NORMALS
#import bitey::gbuffer
#endif
#if RESOLVE
#import bitey::resolve
#endif

struct MaterialVarying {
    @invariant @builtin(position) clip: vec4f,
    @location(0) position: vec3f,
    @location(1) normal: vec3f,
    @location(2) tangent: vec4f,
    @location(3) color: vec4f,
    @location(4) custom: vec4f,
    @location(5) uv: vec2f,
    @location(6) @interpolate(flat) row: vec4u,
#if FADE
    @location(7) @interpolate(flat) fade: u32,
#endif
#if BAKED
    @location(9) map_uv: vec2f,
#endif
#if MOTION
    @location(8) now: vec3f,
    @location(9) last: vec3f,
#endif
#if UV2
    @location(10) uv2: vec2f,
#endif
}

fn placed_vertex(entity: u32, instance: Instance, index: u32) -> VertexIn {
    return placed_as(entity, instance, index, read_vertex(index), view.time);
}

fn placed_as(entity: u32, instance: Instance, index: u32, vertex: Vertex, time: f32) -> VertexIn {
    var in: VertexIn;
    in.position = instance_point(instance, vertex.position);
    in.local = vertex.position;
    in.normal = instance_normal(instance, vertex.normal);
    in.tangent = vec4f(instance_vector(instance, vertex.tangent.xyz), vertex.tangent.w * instance_side(instance));
    in.color = vertex.color;
    in.uv = vertex.uv;
    in.index = index - meshes[instance.mesh].first_vertex;
    in.instance = entity;
    in.material = instance.material;
    in.time = time;
    in = moved_vertex(in);
#if DISPLACE
    in = displace(in, kind_row(in.material));
#endif
    return in;
}

fn placed_clip(in: VertexIn) -> vec4f {
    var clip = view.world_to_clip * vec4f(in.position, 1.0);
#if !SHADOW
    let bias = materials[in.material].depth_bias * 0.001;
    if view.view_to_clip[3].w == 0.0 {
        clip.z *= 1.0 + bias;
    } else {
        clip.z += bias;
    }
#endif
    return clip;
}

@vertex
fn material_vertex(@builtin(vertex_index) index: u32, @builtin(instance_index) drawn: u32) -> MaterialVarying {
    let instance = instance_faced(instance_at(drawn), view.up.xyz, view.back.xyz);
    let in = placed_vertex(entity_at(drawn), instance, index);
    var out: MaterialVarying;
    out.clip = placed_clip(in);
    out.position = in.position;
    out.normal = in.normal;
    out.tangent = in.tangent;
    out.color = in.color;
    out.custom = in.custom;
    out.uv = in.uv;
    out.row = vec4u(in.instance, in.material, turned_over(instance.flags), instance.layers);
#if UV2
    out.uv2 = in.uv2;
#endif
#if FADE
    out.fade = fade_at(drawn);
#endif
#if BAKED
    out.map_uv = vertex_attribute(in, ATTRIBUTE_UV2).xy;
#endif
#if MOTION
    let entity = entity_at(drawn);
    let before = instance_faced(instance_before(entity, instance), view.previous_up.xyz, view.previous_back.xyz);
    let last = placed_as(entity, before, index, vertex_before(entity, instance, index), view.time - view.delta);
    out.now = out.clip.xyw;
    out.last = (view.previous_world_to_clip * vec4f(last.position, 1.0)).xyw;
#endif
    return out;
}

#if FADE
fn faded_out(fade: u32, position: vec2f) -> bool {
    let pixel = vec2u(position);
    let mixed = pixel.x ^ pixel.y;
    var order = 0u;
    for (var bit = 0u; bit < 3u; bit += 1u) {
        let high = 4u - 2u * bit;
        order |= ((pixel.y >> bit) & 1u) << high;
        order |= ((mixed >> bit) & 1u) << (high + 1u);
    }
    let gone = order >= (fade & 31u) * 2u;
    return gone == (fade < 32u);
}
#endif

#if !DEPTH || MASK || THIN || NORMALS
fn unit(v: vec3f) -> vec3f {
    return v * inverseSqrt(max(dot(v, v), 0.00000001));
}

fn to_eye(position: vec3f) -> vec3f {
#if SHADOW
    let lens = vec3f(view.world_to_clip[0].w, view.world_to_clip[1].w, view.world_to_clip[2].w);
    if dot(lens, lens) > 0.0 {
        return unit(view.eye - position);
    }
#endif
    if view.view_to_clip[3].w == 0.0 {
        return unit(view.eye - position);
    }
    return unit(vec3f(view.world_to_view[0].z, view.world_to_view[1].z, view.world_to_view[2].z));
}

fn surface_in(v: MaterialVarying, facing: bool) -> SurfaceIn {
    var in: SurfaceIn;
    let front = facing == (v.row.z == 0u);
    let side = select(-1.0, 1.0, front);
    in.position = v.position;
    in.depth = -(view.world_to_view * vec4f(v.position, 1.0)).z;
    in.instance = v.row.x;
    in.material = v.row.y;
    in.layers = v.row.w;
    in.front = front;
    in.view = to_eye(v.position);
    in.normal = unit(v.normal) * side;
    in.face_normal = in.normal;
    in.tangent = vec4f(unit(v.tangent.xyz) * side, v.tangent.w * side);
    in.color = v.color;
    in.custom = v.custom;
    in.uv = v.uv;
#if UV2
    in.uv2 = v.uv2;
#endif
    in.pixel = v.clip.xy;
    return in;
}

fn found_surface(in: SurfaceIn) -> Surface {
#if SURFACE
    var found = surface(in, kind_row(in.material));
#else
    var found = standard_surface(in);
#endif
    found.instance = in.instance;
    found.material = in.material;
    found.layers = in.layers;
    return found;
}
#endif

#if MASK && SAMPLED
#if EIGHT
const SAMPLE_COUNT: f32 = 8.0;
#else
const SAMPLE_COUNT: f32 = 4.0;
#endif

fn sample_cover(alpha: f32, cutoff: f32) -> u32 {
    let sharp = saturate((alpha - cutoff) / max(fwidth(alpha), 0.0001) + 0.5);
    let count = u32(sharp * SAMPLE_COUNT + 0.5);
    return (1u << count) - 1u;
}
#endif

#if DEPTH && MASK && !THIN && !NORMALS && !MOTION
@fragment
#if SAMPLED
fn material_fragment(v: MaterialVarying, @builtin(front_facing) front: bool) -> @builtin(sample_mask) u32 {
#else
fn material_fragment(v: MaterialVarying, @builtin(front_facing) front: bool) {
#endif
#if FADE
    if faded_out(v.fade, v.clip.xy) {
        discard;
    }
#endif
    let in = surface_in(v, front);
#if SURFACE
    let alpha = found_surface(in).alpha;
#else
    let alpha = standard_alpha(in);
#endif
#if SAMPLED
    return sample_cover(alpha, materials[in.material].cutoff);
#else
    if alpha < materials[in.material].cutoff {
        discard;
    }
#endif
}
#endif

#if DEPTH && THIN
fn thin_cover(surface: Surface) -> f32 {
    let shade = saturate(dot(surface.color, vec3f(0.2126, 0.7152, 0.0722)));
    if (surface.flags & MATERIAL_MULTIPLY) != 0u {
        return surface.alpha * (1.0 - shade);
    }
    if surface.transmission <= 0.0 {
        return surface.alpha;
    }
    let toward = saturate(dot(surface.normal, surface.view));
    let grazing = 1.0 - toward;
    let squared = grazing * grazing;
    let f0 = dielectric_f0(surface.reflectance);
    let enters = (1.0 - f0) * (1.0 - squared * squared * grazing);
    let bent = select(1.0, toward, surface.thickness > 0.0);
    let clear = surface.transmission * (1.0 - saturate(surface.metallic)) * shade * enters * enters * bent;
    return surface.alpha * (1.0 - clear);
}

fn thin_step(position: vec2f) -> f32 {
    let pixel = vec2u(position);
    let mixed = pixel.x ^ pixel.y;
    let order = ((mixed & 1u) << 3u) | ((pixel.y & 1u) << 2u) | (mixed & 2u) | ((pixel.y & 2u) >> 1u);
    return (f32(order) + 0.5) / 16.0;
}

@fragment
fn material_fragment(v: MaterialVarying, @builtin(front_facing) front: bool) {
#if FADE
    if faded_out(v.fade, v.clip.xy) {
        discard;
    }
#endif
    let found = found_surface(surface_in(v, front));
#if MASK
    if found.alpha < materials[found.material].cutoff {
        discard;
    }
#endif
    if thin_cover(found) <= thin_step(v.clip.xy) {
        discard;
    }
}
#endif

#if DEPTH && FADE && !MASK && !THIN && !NORMALS && !MOTION
@fragment
fn material_fragment(v: MaterialVarying) {
    if faded_out(v.fade, v.clip.xy) {
        discard;
    }
}
#endif

#if !DEPTH
fn marked(found: Surface, across: vec3f, down: vec3f) -> Surface {
#if NO_DECALS
    return found;
#else
    return decaled(found, across, down);
#endif
}

fn unlit_color(found: Surface, pixel: vec2f) -> vec3f {
#if NO_FLAT_LIGHTS
    return found.color;
#else
    if light_params.tiles.y <= 0.0 {
        return found.color;
    }
    return found.color * flat_light(u32(light_params.tiles.y), found.position.xy, pixel, FLAT_PLAIN, found.layers);
#endif
}
#endif

#if SURFACES
fn held_found(bare: Surface, across: vec3f, down: vec3f, pixel: vec2f) -> GBufferOut {
    let found = marked(bare, across, down);
#if SHADE
#if GLOWS
    let glow = found.emissive;
#else
    let glow = vec3f(0.0);
#endif
    return held_by_instance(found, glow, f32(materials[found.material].kind) + 1.0);
#else
    if (found.flags & MATERIAL_UNLIT) != 0u {
        return held_by_instance(found, unlit_color(found, pixel) + found.emissive, HELD_NOTHING);
    }
    return held_by_instance(found, found.emissive, HELD_STANDARD);
#endif
}

#if !CLUSTERS
@fragment
fn material_fragment(v: MaterialVarying, @builtin(front_facing) front: bool) -> GBufferOut {
#if FADE
    if faded_out(v.fade, v.clip.xy) {
        discard;
    }
#endif
    let in = surface_in(v, front);
    let across = dpdx(in.position);
    let down = dpdy(in.position);
    let found = found_surface(in);
#if MASK
    if found.alpha < materials[in.material].cutoff {
        discard;
    }
#endif
    return held_found(found, across, down, in.pixel);
}
#endif
#endif

#if MAPS
@fragment
fn material_fragment(v: MaterialVarying, @builtin(front_facing) front: bool) -> @location(0) vec4f {
#if FADE
    if faded_out(v.fade, v.clip.xy) {
        discard;
    }
#endif
    let in = surface_in(v, front);
#if MASK
    if found_surface(in).alpha < materials[in.material].cutoff {
        discard;
    }
#endif
    return baked_light(in.instance, v.map_uv);
}
#endif

#if GUIDES
struct GuidedOut {
    @location(0) color: vec4f,
    @location(1) diffuse: vec4f,
    @location(2) specular: vec4f,
}

var<private> guide_diffuse: vec3f = vec3f(0.5);
var<private> guide_specular: vec3f;

fn guide(surface: Surface) {
    if (surface.flags & MATERIAL_UNLIT) != 0u {
        return;
    }
    let albedos = albedos_of(brdf_of(surface));
    guide_diffuse = albedos.diffuse;
    guide_specular = albedos.specular;
}

fn guided(color: vec4f) -> GuidedOut {
    return GuidedOut(color, vec4f(guide_diffuse, 1.0), vec4f(guide_specular, 1.0));
}
#endif

#if RESOLVE
#if GUIDES
@fragment
fn resolve_fragment(@builtin(position) at: vec4f) -> GuidedOut {
    return guided(resolved(at));
}
#else
@fragment
fn resolve_fragment(@builtin(position) at: vec4f) -> @location(0) vec4f {
    return resolved(at);
}
#endif

fn resolved(at: vec4f) -> vec4f {
    screen_pixel = at.xy;
    screen_solid = true;
    let normals = textureLoad(held_normals, vec2i(at.xy), 0);
    var found = held_surface(at.xy, normals);
    let across = dpdx(found.position);
    let down = dpdy(found.position);
    if normals.a < 0.5 {
        discard;
    }
#if SHADE
#if GUIDES
    guide(found);
#endif
    return painted(vec4f(shade(found, kind_row(found.material)).rgb - found.emissive, 0.0));
#else
    if !held_by_entity(at.xy) {
        found = marked(found, across, down);
    }
#if GUIDES
    guide(found);
#endif
    return painted(vec4f(full_lighting(found) + found.emissive, 0.0));
#endif
}
#endif

#if !DEPTH && !SURFACES && !RESOLVE && !MAPS
var<private> screen_depth: f32;
#if BAKED
var<private> map_spot: vec2f;
#endif

fn lit_surface(in: SurfaceIn) -> vec4f {
    let across = place_across(in.position);
    let down = place_down(in.position);
    screen_pixel = in.pixel;
#if BLEND
    glass_across = array<vec3f, 2>(across, place_across(in.normal));
    glass_down = array<vec3f, 2>(down, place_down(in.normal));
#endif
#if !BLEND
    screen_solid = true;
#endif
    var found = found_surface(in);
#if BAKED
    found.baked = baked_light(in.instance, map_spot);
#endif
#if MASK && !SAMPLED
    if found.alpha < materials[in.material].cutoff {
        discard;
    }
#endif
    found = marked(found, across, down);
#if GUIDES
    guide(found);
#endif
#if SHADE
    let shaded = shade(found, kind_row(in.material));
    let color = shaded.rgb;
    let alpha = shaded.a;
#else
    var color = found.color;
    let alpha = found.alpha;
    if (found.flags & MATERIAL_UNLIT) == 0u {
        color = full_lighting(found);
    } else {
        color = unlit_color(found, in.pixel);
    }
    color += seen_glow(found);
#endif
#if BLEND
    let flags = materials[in.material].flags;
    let foggy = (flags & MATERIAL_NO_FOG) == 0u;
    if (flags & MATERIAL_MULTIPLY) != 0u {
        var film = mix(vec3f(1.0), found.color, found.alpha);
        if foggy {
            film = mix(vec3f(1.0), film, scene_fog(vec4f(vec3f(1.0), 0.0), in.position).rgb);
        }
        return vec4f(painted_film(film), 1.0);
    }
    let premultiplied = (flags & MATERIAL_PREMULTIPLIED) != 0u;
    let scale = select(alpha, 1.0, premultiplied);
    let cover = select(alpha, 0.0, (flags & MATERIAL_ADD) != 0u);
    if !foggy {
        return layered(painted(vec4f(color * scale, cover)), vec4f(in.pixel, screen_depth, 1.0));
    }
    let own = scene_fog(vec4f((color - glass_seen) * scale, cover), in.position);
    let clear = scene_fog(vec4f(vec3f(0.0), cover), in.position).rgb * glass_share;
    return layered(painted(vec4f(own.rgb - clear + glass_seen * scale, cover)), vec4f(in.pixel, screen_depth, 1.0));
#else
#if SORTED
    return painted(scene_fog(vec4f(color, 1.0), in.position));
#else
    return painted(vec4f(color, 1.0));
#endif
#endif
}

#if !CLUSTERS
fn lit_fragment(v: MaterialVarying, front: bool) -> vec4f {
#if FADE
    if faded_out(v.fade, v.clip.xy) {
        discard;
    }
#endif
    screen_depth = v.clip.z;
#if BAKED
    map_spot = v.map_uv;
#endif
    return lit_surface(surface_in(v, front));
}

#if GUIDES
@fragment
fn material_fragment(v: MaterialVarying, @builtin(front_facing) front: bool) -> GuidedOut {
    return guided(lit_fragment(v, front));
}
#else
@fragment
fn material_fragment(v: MaterialVarying, @builtin(front_facing) front: bool) -> @location(0) vec4f {
    return lit_fragment(v, front);
}
#endif
#endif
#endif

#if CLUSTERS
#import bitey::cluster_shade
#endif

#if DEPTH
#if NORMALS || MOTION
@fragment
fn material_fragment(v: MaterialVarying, @builtin(front_facing) front: bool) -> PrepassOut {
#if FADE
    if faded_out(v.fade, v.clip.xy) {
        discard;
    }
#endif
    var out: PrepassOut;
#if NORMALS
    let found = found_surface(surface_in(v, front));
#if MASK
    if found.alpha < materials[v.row.y].cutoff {
        discard;
    }
#endif
    out.normals = vec4f(octahedral_of(found.normal), found.roughness, f32(materials[v.row.y].kind + 1u));
#else
#if MASK
    let in = surface_in(v, front);
#if SURFACE
    let alpha = found_surface(in).alpha;
#else
    let alpha = standard_alpha(in);
#endif
    if alpha < materials[in.material].cutoff {
        discard;
    }
#endif
#endif
#if MOTION
    out.motion = motion_between(v.now, v.last);
#endif
    return out;
}
#endif
#endif

#if OVERDRAW
@fragment
fn material_fragment(v: MaterialVarying) -> @location(0) vec4f {
    return vec4f(1.0, 0.0, 0.0, 0.0);
}
#endif
