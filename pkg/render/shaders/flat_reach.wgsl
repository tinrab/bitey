struct ReachJob {
    at: vec2f,
    along: vec2f,
    first: u32,
    count: u32,
    whole: u32,
    radius: f32,
}

struct ReachEdge {
    a: vec2f,
    b: vec2f,
    rim: f32,
    lit: u32,
}

@group(0) @binding(0) var<storage, read> reach_jobs: array<ReachJob>;
@group(0) @binding(1) var<storage, read> reach_edges: array<ReachEdge>;
@group(0) @binding(2) var<storage, read_write> reach_out: array<f32>;

const REACH_ENTRIES: u32 = 1024u;

fn reach_cross(a: vec2f, b: vec2f) -> f32 {
    return a.x * b.y - a.y * b.x;
}

@compute @workgroup_size(64)
fn reach(@builtin(global_invocation_id) id: vec3u) {
    if id.y >= arrayLength(&reach_jobs) {
        return;
    }
    let job = reach_jobs[id.y];
    let place = (f32(id.x) + 0.5) / f32(REACH_ENTRIES);
    var origin = job.at;
    var direction = job.along;
    if job.whole != 0u {
        let side = vec2f(job.along.y, -job.along.x);
        origin += side * (place - 0.5) * 2.0 * job.radius - job.along * 3.0 * job.radius;
    } else {
        let angle = (place - 0.5) * 6.2831853;
        direction = vec2f(cos(angle), sin(angle));
    }
    var nearest = 3.0e30;
    for (var i = 0u; i < job.count; i += 1u) {
        let edge = reach_edges[job.first + i];
        let along = edge.b - edge.a;
        let turn = reach_cross(direction, along);
        if abs(turn) < 0.0000001 || (edge.lit != 0u && turn < 0.0) {
            continue;
        }
        let gap = edge.a - origin;
        let far = reach_cross(gap, along) / turn;
        let share = reach_cross(gap, direction) / turn;
        if far > 0.0 && share >= -0.0001 && share <= 1.0001 {
            nearest = min(nearest, far + edge.rim);
        }
    }
    reach_out[id.y * REACH_ENTRIES + id.x] = nearest;
}
