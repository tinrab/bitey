#import bitey::core
#import bitey::prepass

struct SkyMotion {
    @builtin(position) position: vec4f,
    @location(0) uv: vec2f,
}

@vertex
fn sky_vertex(@builtin(vertex_index) index: u32) -> SkyMotion {
    var out: SkyMotion;
    out.position = screen_corner(index);
    out.uv = vec2f(out.position.x * 0.5 + 0.5, 0.5 - out.position.y * 0.5);
    return out;
}

@fragment
fn sky_fragment(in: SkyMotion) -> PrepassOut {
    var out: PrepassOut;
    let now = vec3f(in.uv.x * 2.0 - 1.0, 1.0 - in.uv.y * 2.0, 1.0);
    let lens = view.view_to_clip;
    let flat = lens[3].w != 0.0;
    var reach = vec2f(view.sky_reach * view.size.x * view.texel.y, view.sky_reach);
    var middle = -view.jitter;
    if view.sky_reach <= 0.0 {
        reach = 1.0 / vec2f(lens[0].x, lens[1].y);
        middle = lens[2].xy;
    }
    let moved = view.jitter - view.previous_jitter;
    let turn = mat3x3f(view.world_to_view[0].xyz, view.world_to_view[1].xyz, view.world_to_view[2].xyz);
    let last = view.previous_world_to_clip * vec4f(vec3f((now.xy + middle) * reach, -1.0) * turn, 0.0);
    let ahead = select(last.w, -last.z / lens[2].z, flat);
    let side = select(last.xy + (lens[2].xy + moved) * ahead, last.xy, flat) / vec2f(lens[0].x, lens[1].y);
    out.motion = motion_between(now, vec3f(side / reach - (middle + moved) * ahead, ahead));
    return out;
}
