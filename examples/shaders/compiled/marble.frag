#version 450

layout(location = 1) in vec3 normal;
layout(location = 5) in vec2 uv;
layout(location = 0) out vec4 color;

layout(set = 3, binding = 0) uniform texture2D veins;
layout(set = 3, binding = 1) uniform sampler smooth_sampler;

float vein(vec2 at) {
    float sum = 0.0;
    float share = 0.5;
    for (int k = 0; k < 4; k += 1) {
        sum += texture(sampler2D(veins, smooth_sampler), at).r * share;
        at = mat2(1.6, 1.2, -1.2, 1.6) * at + vec2(0.17, 0.31);
        share *= 0.5;
    }
    return sum;
}

void main() {
    vec2 at = uv * vec2(2.0, 1.0);
    float bend = vein(at * 0.5);
    float line = abs(sin((at.x + at.y * 1.7 + bend * 2.4) * 6.2831853));
    vec3 stone = mix(vec3(0.02, 0.09, 0.08), vec3(0.05, 0.32, 0.25), bend);
    stone = mix(vec3(0.95, 0.78, 0.36), stone, smoothstep(0.0, 0.22, line));
    vec3 lit = normalize(normal);
    float sun = max(dot(lit, normalize(vec3(0.5, 0.75, 0.45))), 0.0);
    float sky = lit.y * 0.5 + 0.5;
    color = vec4(stone * (sun * 1.6 + sky * 0.45 + 0.08), 1.0);
}
