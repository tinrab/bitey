#import bitey::core
#import bitey::light_rows
#import bitey::equirect

fn picture_level(position: vec3f, texel: f32, levels: f32) -> f32 {
    let deep = select(1.0, max(light_depth(position), 0.0), view.view_to_clip[3].w == 0.0);
    let pixel = 2.0 * deep / max(abs(view.view_to_clip[1].y) * view.size.y, 0.000001);
    return clamp(log2(max(pixel / max(texel, 0.0000001), 0.000001)), 0.0, levels);
}

fn light_picture(row: LightRow, position: vec3f) -> vec3f {
    let frame = light_frames[row.kind >> LIGHT_FRAME_SHIFT];
#if BOUND
    let shape = texture_shape(frame.picture);
    let texels = shape.x;
    let levels = shape.z - 1.0;
#else
    let texels = frame.texels;
    let levels = frame.levels;
#endif
    let offset = position - row.position;
    let across = vec2f(dot(offset, frame.right), -dot(offset, frame.up));
    let along = dot(offset, row.direction);
    let edge = 0.5 / max(texels, 1.0);
    var uv = vec2f(0.5);
    var texel = 1.0;
    switch light_kind(row) {
        case LIGHT_SUN: {
            uv = across / (2.0 * vec2f(frame.half_width, frame.half_height)) + 0.5;
            texel = 2.0 * frame.half_width / texels;
        }
        case LIGHT_POINT: {
            let d = offset / max(length(offset), 0.000001);
            uv = equirect_uv(vec3f(dot(d, frame.right), dot(d, frame.up), -dot(d, row.direction)));
            uv.y = clamp(uv.y, edge, 1.0 - edge);
            texel = 6.2831853 * length(offset) / texels;
        }
        case LIGHT_SPOT: {
            let flat = across * frame.narrow / max(along, 0.000001);
            uv = clamp(flat * 0.5 + 0.5, vec2f(edge), vec2f(1.0 - edge));
            texel = 2.0 * max(along, 0.0) / (max(frame.narrow, 0.000001) * texels);
        }
        default: {
            uv = clamp(across / (2.0 * vec2f(frame.half_width, frame.half_height)) + 0.5, vec2f(edge), vec2f(1.0 - edge));
            return texture_color_at(frame.picture, uv, levels).rgb;
        }
    }
    return texture_color_at(frame.picture, uv, picture_level(position, texel, levels)).rgb;
}
