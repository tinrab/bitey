struct RefitJob {
    source: u32,
    output: u32,
    triangles_at: u32,
    first_vertex: u32,
}

@group(0) @binding(0) var<storage, read_write> rows: array<vec4u>;
@group(0) @binding(1) var<storage, read> corners: array<u32>;
@group(0) @binding(2) var<storage, read> tasks: array<vec4u>;
@group(0) @binding(3) var<uniform> level: vec4u;

const NONE: u32 = 0xffffffffu;
const LEAF: u32 = 0x80000000u;
const FAR: f32 = 1.0e30;
const GROUPS_WIDE: u32 = 65535u;

fn corner(index: u32) -> vec3f {
    let at = index * 8u;
    return vec3f(bitcast<f32>(corners[at]), bitcast<f32>(corners[at + 1u]), bitcast<f32>(corners[at + 2u]));
}

fn put_side(job: RefitJob, node: u32, side: u32) {
    let from_row = job.source + node * 4u + side * 2u;
    let to_row = job.output + node * 4u + side * 2u;
    let link = rows[from_row].w;
    var low = vec3f(FAR);
    var high = vec3f(-FAR);
    if link == NONE {
        high = vec3f(FAR);
    } else if (link & LEAF) != 0u {
        let first = job.triangles_at + (link & 0x0fffffffu);
        let count = ((link >> 28u) & 7u) + 1u;
        for (var k = 0u; k < count; k += 1u) {
            let triangle = rows[first + k].xyz + job.first_vertex;
            for (var i = 0u; i < 3u; i += 1u) {
                let p = corner(triangle[i]);
                low = min(low, p);
                high = max(high, p);
            }
        }
    } else {
        let child = job.output + link * 4u;
        let a = bitcast<vec3f>(rows[child].xyz);
        let b = bitcast<vec3f>(rows[child + 1u].xyz);
        let c = bitcast<vec3f>(rows[child + 2u].xyz);
        let d = bitcast<vec3f>(rows[child + 3u].xyz);
        low = min(a, c);
        high = b;
        if d.x < FAR {
            high = max(b, d);
        }
    }
    rows[to_row] = vec4u(bitcast<vec3u>(low), link);
    rows[to_row + 1u] = vec4u(bitcast<vec3u>(high), 0u);
}

@compute @workgroup_size(64)
fn refit_compute(@builtin(workgroup_id) group: vec3u, @builtin(local_invocation_index) local: u32) {
    let index = group.x + group.y * GROUPS_WIDE;
    if index >= level.y {
        return;
    }
    let task_row = tasks[level.x + index];
    if local >= task_row.z {
        return;
    }
    let words = tasks[task_row.x];
    let job = RefitJob(words.x, words.y, words.z, words.w);
    let node = task_row.y + local;
    put_side(job, node, 0u);
    put_side(job, node, 1u);
}
