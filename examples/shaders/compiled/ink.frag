#version 450

layout(location = 0) in vec2 uv;
layout(location = 0) out vec4 color;

layout(set = 0, binding = 0) uniform texture2D picture;
layout(set = 0, binding = 1) uniform sampler smooth_sampler;
layout(set = 0, binding = 2) uniform Ink {
    float pitch;
    float turn;
    float edge;
} ink;

float brightness(vec2 at) {
    vec3 seen = textureLod(sampler2D(picture, smooth_sampler), at, 0.0).rgb;
    return sqrt(dot(seen, vec3(0.2126, 0.7152, 0.0722)));
}

void main() {
    vec2 size = vec2(textureSize(sampler2D(picture, smooth_sampler), 0));
    mat2 turned = mat2(cos(ink.turn), sin(ink.turn), -sin(ink.turn), cos(ink.turn));
    vec2 place = turned * (uv * size) / ink.pitch;
    vec2 middle = floor(place) + 0.5;
    vec2 source = transpose(turned) * (middle * ink.pitch) / size;
    float radius = sqrt(1.0 - brightness(source)) * 0.72;
    float covered = 1.0 - smoothstep(radius - ink.edge, radius + ink.edge, length(place - middle));
    vec3 seen = textureLod(sampler2D(picture, smooth_sampler), source, 0.0).rgb;
    vec3 paper = vec3(0.93, 0.89, 0.8);
    vec3 dye = seen / max(max(seen.r, max(seen.g, seen.b)), 0.001) * 0.32;
    color = vec4(mix(paper, dye, covered), 1.0);
}
