fn cluster_mirrored(instance: Instance, record: vec2u) -> bool {
    return (turned_over(instance.flags) != 0u) != ((record.x & SHOWN_TURNED) != 0u);
}

fn cluster_clip(instance: Instance, position: vec3f) -> vec4f {
    var clip = view.world_to_clip * vec4f(position, 1.0);
#if !SHADOW
    let bias = materials[instance.material].depth_bias * 0.001;
    if view.view_to_clip[3].w == 0.0 {
        clip.z *= 1.0 + bias;
    } else {
        clip.z += bias;
    }
#endif
    return clip;
}
