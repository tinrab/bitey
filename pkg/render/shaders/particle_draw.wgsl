#import bitey::core
#import bitey::scene_fog
#import bitey::light
#import bitey::flat_light
#import bitey::particle_types
#import bitey::layers

@group(3) @binding(0) var<storage, read> particles: array<Particle>;
@group(3) @binding(1) var<storage, read> emitters: array<ParticleEmitter>;
#if !BOUND
@group(3) @binding(2) var particle_depth: texture_depth_2d;
#endif

struct ParticleVertex {
    @builtin(position) clip: vec4f,
    @location(0) world: vec3f,
    @location(1) corner: vec2f,
    @location(2) @interpolate(flat) color: vec4f,
    @location(3) @interpolate(flat) softness: f32,
    @location(4) @interpolate(flat) ids: vec2u,
}

fn particle_frame(emitter: ParticleEmitter, particle: Particle) -> u32 {
    let count = emitter.frames;
    if (emitter.flags & PARTICLE_ANY_FRAME) != 0u {
        return emitter.first_frame + particle.seed % count;
    }
    var step = u32(particle.age * f32(count));
    if emitter.steps.w > 0.0 {
        step = u32(particle.age * particle.life * emitter.steps.w);
        if emitter.frame_mode == 0u {
            step = step % count;
        }
        if emitter.frame_mode == 2u && count > 1u {
            let around = count * 2u - 2u;
            step = step % around;
            step = select(around - step, step, step < count);
        }
    }
    return emitter.first_frame + min(step, count - 1u);
}

@vertex
fn particle_draw_vertex(@builtin(vertex_index) vertex: u32, @builtin(instance_index) index: u32) -> ParticleVertex {
    var out: ParticleVertex;
    let particle = particles[index];
    if particle.info == 0u {
        out.clip = vec4f(0.0, 0.0, 0.0, 1.0);
        return out;
    }
    let owner = particle_emitter(particle.info);
    let emitter = emitters[owner];
    let size = mix(emitter.size, emitter.size_end, particle.age);
    let corner = vec2f(f32(vertex & 1u), f32(vertex >> 1u)) * 2.0 - 1.0;
    let right = vec3f(view.world_to_view[0].x, view.world_to_view[1].x, view.world_to_view[2].x);
    let up = vec3f(view.world_to_view[0].y, view.world_to_view[1].y, view.world_to_view[2].y);
    var turn = vec2f(cos(particle.angle), sin(particle.angle));
    var tall = 1.0;
    if (emitter.flags & PARTICLE_ALONG) != 0u {
        let moving = vec2f(dot(particle.velocity, right), dot(particle.velocity, up));
        let speed = length(moving);
        if speed > 0.000001 {
            let base = vec2f(moving.y, -moving.x) / speed;
            turn = vec2f(base.x * turn.x - base.y * turn.y, base.x * turn.y + base.y * turn.x);
        }
        tall += emitter.stretch * speed;
    }
    let placed = vec2f(corner.x, corner.y * tall);
    let turned = vec2f(placed.x * turn.x - placed.y * turn.y, placed.x * turn.y + placed.y * turn.x);
    out.world = particle.at + (right * turned.x + up * turned.y) * size * 0.5;
    out.clip = view.world_to_clip * vec4f(out.world, 1.0);
    out.corner = corner;
    out.color = mix(emitter.color, emitter.color_end, particle.age);
    out.softness = max(size * 0.5, 0.0001);
    out.ids = vec2u(owner, particle_frame(emitter, particle));
    return out;
}

fn particle_fade(in: ParticleVertex) -> f32 {
#if BOUND
    let depth = textureLoad(light_depths, min(vec2u(in.clip.xy), textureDimensions(light_depths) - 1u), 0);
#else
    let depth = textureLoad(particle_depth, vec2u(in.clip.xy), 0);
#endif
    if depth <= 0.0 {
        return 1.0;
    }
    if view.view_to_clip[3].w != 0.0 {
        return select(0.0, 1.0, in.clip.z >= depth);
    }
    let behind = world_at(in.clip.xy * view.texel, depth);
    let gap = (view.world_to_view * vec4f(in.world - behind, 0.0)).z;
    return saturate(gap / in.softness);
}

fn particle_texel(emitter: ParticleEmitter, frame: u32, corner: vec2f) -> vec4f {
    let local = vec2f(corner.x * 0.5 + 0.5, 0.5 - corner.y * 0.5);
    let size = texture_size(emitter.image);
    var extent = emitter.sheet.zw;
    var origin = vec2f(0.0);
    if emitter.sheet.x <= 1.0 && emitter.sheet.y <= 1.0 {
        extent = size;
    } else {
        let columns = max(u32(emitter.steps.z), 1u);
        origin = emitter.steps.x + vec2f(f32(frame % columns), f32(frame / columns)) * (extent + emitter.steps.y);
    }
    let across = dpdx(local) * extent;
    let down = dpdy(local) * extent;
    let reach = select(abs(across) + abs(down), vec2f(1.0), pixel_snaps());
    if ((emitter.flags & PARTICLE_CRISP) != 0u || texture_is_crisp(emitter.image)) && max(reach.x, reach.y) < 1.01 {
        return texture_color_texels(emitter.image, origin + clamp(local, vec2f(0.0), vec2f(1.0)) * extent, origin, origin + extent, reach);
    }
    return texture_color_part(emitter.image, (origin + local * extent) / size, vec4f(origin, origin + extent) / size.xyxy, across / size, down / size);
}

fn particle_light(in: ParticleVertex) -> vec3f {
#if !NO_FLAT_LIGHTS
    if light_params.tiles.y > 0.0 {
        return flat_light(u32(light_params.tiles.y), in.world.xy, in.clip.xy, FLAT_PLAIN, 0xffffffffu);
    }
#endif
    let toward = vec3f(view.world_to_view[0].z, view.world_to_view[1].z, view.world_to_view[2].z);
    var surface = blank_surface();
    surface.position = in.world;
    surface.depth = -(view.world_to_view * vec4f(in.world, 1.0)).z;
    surface.view = normalize(select(toward, view.eye - in.world, view.view_to_clip[3].w == 0.0));
    surface.normal = surface.view;
    surface.face_normal = surface.view;
    surface.roughness = 1.0;
    surface.reflectance = 0.0;
    surface.layers = 0xffffffffu;
    surface.pixel = in.clip.xy;
    return lighting(surface);
}

@fragment
fn particle_draw_fragment(in: ParticleVertex) -> @location(0) vec4f {
    let emitter = emitters[in.ids.x];
    var color = in.color;
    if emitter.image != 0u {
        color *= particle_texel(emitter, in.ids.y, in.corner);
    } else {
        let edge = saturate(1.0 - dot(in.corner, in.corner));
        color.a *= edge * edge;
    }
#if !NO_LIT_PARTICLES
    if (emitter.flags & PARTICLE_LIT) != 0u {
        color = vec4f(color.rgb * mix(particle_light(in), vec3f(1.0), saturate(emitter.glow)), color.a);
    }
#endif
    let alpha = color.a * particle_fade(in);
    if alpha <= 0.0 {
        discard;
    }
    return layered(painted(scene_fog(vec4f(color.rgb * alpha, alpha * (1.0 - saturate(emitter.glow))), in.world)), in.clip);
}

@fragment
fn overdraw_fragment() -> @location(0) vec4f {
    return vec4f(1.0, 0.0, 0.0, 0.0);
}
