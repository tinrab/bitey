struct VolumeRow {
    previous_world_to_clip: mat4x4f,
    previous_plane: vec4f,
    ray: vec4f,
    size: vec3f,
    history: f32,
    near: f32,
    reach: f32,
    previous_near: f32,
    previous_reach: f32,
    color: vec3f,
    density: f32,
    drift: vec3f,
    noise: f32,
    noise_size: f32,
    falloff: f32,
    height: f32,
    lean: f32,
    suns: f32,
    lamps: f32,
    ambient: f32,
    absorbs: f32,
    boxes: u32,
    frame: u32,
    perspective: u32,
    lights: u32,
}

fn volume_depth(row: VolumeRow, slice: f32) -> f32 {
    let part = slice / row.size.z;
    return row.near + (row.reach - row.near) * part * part;
}
