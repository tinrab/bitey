#import bitey::core

@group(1) @binding(0) var<storage, read> occluder_instances: array<u32>;

@vertex
fn cull_occluder_vertex(@builtin(vertex_index) vertex: u32, @builtin(instance_index) index: u32) -> @builtin(position) vec4f {
    let row = instance_faced(instances[occluder_instances[index] & VISIBLE_INDEX], view.up.xyz, view.back.xyz);
    return view.world_to_clip * vec4f(instance_point(row, read_position(vertex)), 1.0);
}
