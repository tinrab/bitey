#import bitey::octahedral

struct SkinJob {
    source: u32,
    output: u32,
    vertices: u32,
    first_skin: u32,
    first_joint: u32,
    joints: u32,
    first_morph: u32,
    first_active: u32,
    active_count: u32,
    influences: u32,
    first_before: u32,
    before: u32,
}

@group(0) @binding(0) var<storage, read_write> vertex_words: array<u32>;
@group(0) @binding(1) var<storage, read> skin_words: array<vec2u>;
@group(0) @binding(2) var<storage, read> joint_rows: array<vec4f>;
@group(0) @binding(3) var<storage, read> morph_values: array<f32>;
@group(0) @binding(4) var<storage, read> jobs: array<SkinJob>;
@group(0) @binding(5) var<storage, read> tasks: array<vec2u>;
@group(0) @binding(6) var<storage, read_write> positions_before: array<u32>;

const BEFORE_COPY: u32 = 1u;
const BEFORE_FRESH: u32 = 2u;

const VERTEX_WORDS: u32 = 8u;
const MORPH_VALUES: u32 = 9u;
const GROUP: u32 = 64u;
const ROW_OF_GROUPS: u32 = 65535u;

fn sign_of(v: vec2f) -> vec2f { return select(vec2f(-1.0), vec2f(1.0), v >= vec2f(0.0)); }

fn fold(n: vec3f) -> vec2f {
    let sum = abs(n.x) + abs(n.y) + abs(n.z);
    if (sum <= 0.0) { return vec2f(0.0, 1.0); }
    let p = n.xy / sum;
    if (n.z >= 0.0) { return p; }
    return (vec2f(1.0) - abs(p.yx)) * sign_of(p);
}

fn write_tangent(t: vec3f, flipped: u32) -> u32 {
    let p = vec2i(round(clamp(fold(t), vec2f(-1.0), vec2f(1.0)) * 16383.0));
    return (bitcast<u32>(p.x) & 0x7FFFu) | ((bitcast<u32>(p.y) & 0x7FFFu) << 15u) | flipped;
}

fn safe_normal(v: vec3f, otherwise: vec3f) -> vec3f {
    let length_squared = dot(v, v);
    if (!(length_squared > 1.0e-24)) { return otherwise; }
    return v * inverseSqrt(length_squared);
}

fn influence(job: SkinJob, k: u32, i: u32) -> vec2u {
    if (job.influences == 0u) {
        let words = skin_words[job.first_skin + k];
        return vec2u((words.x >> (i * 8u)) & 0xFFu, (words.y >> (i * 8u)) & 0xFFu);
    }
    let at = k * job.influences + i;
    let word = skin_words[job.first_skin + at / 2u][at & 1u];
    return vec2u(word & 0xFFFFu, word >> 16u);
}

fn skin_vertex(job: SkinJob, k: u32) {
    let origin = (job.source + k) * VERTEX_WORDS;
    let place = (job.output + k) * VERTEX_WORDS;
    var position = vec3f(bitcast<f32>(vertex_words[origin]), bitcast<f32>(vertex_words[origin + 1u]), bitcast<f32>(vertex_words[origin + 2u]));
    var normal = octahedral(unpack2x16snorm(vertex_words[origin + 3u]));
    let tangent_word = vertex_words[origin + 6u];
    var tangent = read_tangent(tangent_word).xyz;

    for (var a = 0u; a < job.active_count; a++) {
        let pair = tasks[job.first_active + a];
        let weight = bitcast<f32>(pair.y);
        let at = job.first_morph + (pair.x * job.vertices + k) * MORPH_VALUES;
        position += weight * vec3f(morph_values[at], morph_values[at + 1u], morph_values[at + 2u]);
        normal += weight * vec3f(morph_values[at + 3u], morph_values[at + 4u], morph_values[at + 5u]);
        tangent += weight * vec3f(morph_values[at + 6u], morph_values[at + 7u], morph_values[at + 8u]);
    }
    normal = safe_normal(normal, vec3f(0.0, 1.0, 0.0));
    tangent = safe_normal(tangent - normal * dot(tangent, normal), vec3f(1.0, 0.0, 0.0));

    if (job.joints > 0u) {
        let count = select(job.influences, 4u, job.influences == 0u);
        var total = 0.0;
        var x = vec4f(0.0);
        var y = vec4f(0.0);
        var z = vec4f(0.0);
        for (var i = 0u; i < count; i++) {
            let pull = influence(job, k, i);
            let share = f32(pull.y);
            if (share == 0.0) { continue; }
            let row = (job.first_joint + min(pull.x, job.joints - 1u)) * 3u;
            total += share;
            x += share * joint_rows[row];
            y += share * joint_rows[row + 1u];
            z += share * joint_rows[row + 2u];
        }
        if (total > 0.0) {
            x /= total;
            y /= total;
            z /= total;
            position = vec3f(dot(x, vec4f(position, 1.0)), dot(y, vec4f(position, 1.0)), dot(z, vec4f(position, 1.0)));
            let facing = select(-1.0, 1.0, dot(x.xyz, cross(y.xyz, z.xyz)) >= 0.0);
            let across = vec3f(dot(cross(y.xyz, z.xyz), normal), dot(cross(z.xyz, x.xyz), normal), dot(cross(x.xyz, y.xyz), normal));
            normal = safe_normal(across * facing, normal);
            tangent = safe_normal(vec3f(dot(x.xyz, tangent), dot(y.xyz, tangent), dot(z.xyz, tangent)), tangent);
        }
    }

    let kept = (job.first_before + k) * 3u;
    if (job.before == BEFORE_COPY) {
        positions_before[kept] = vertex_words[place];
        positions_before[kept + 1u] = vertex_words[place + 1u];
        positions_before[kept + 2u] = vertex_words[place + 2u];
    } else if (job.before == BEFORE_FRESH) {
        positions_before[kept] = bitcast<u32>(position.x);
        positions_before[kept + 1u] = bitcast<u32>(position.y);
        positions_before[kept + 2u] = bitcast<u32>(position.z);
    }
    vertex_words[place] = bitcast<u32>(position.x);
    vertex_words[place + 1u] = bitcast<u32>(position.y);
    vertex_words[place + 2u] = bitcast<u32>(position.z);
    vertex_words[place + 3u] = pack2x16snorm(fold(normal));
    vertex_words[place + 4u] = vertex_words[origin + 4u];
    vertex_words[place + 5u] = vertex_words[origin + 5u];
    vertex_words[place + 6u] = write_tangent(tangent, tangent_word & 0x80000000u);
    vertex_words[place + 7u] = vertex_words[origin + 7u];
}

@compute @workgroup_size(64)
fn skin_compute(@builtin(workgroup_id) group: vec3u, @builtin(local_invocation_index) local: u32) {
    let index = group.x + group.y * ROW_OF_GROUPS;
    if (index >= tasks[0].x) { return; }
    let task_row = tasks[index + 1u];
    let job = jobs[task_row.x];
    let k = task_row.y * GROUP + local;
    if (k < job.vertices) { skin_vertex(job, k); }
}
