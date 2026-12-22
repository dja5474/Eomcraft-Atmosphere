#include "/tracefx/fx/depth.glsl"

uniform int kind;
uniform vec4 rect;
uniform float time;
uniform float strength;

in vec2 local;
flat in vec4 params;
out vec4 color;

float Hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float Noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(Hash(i), Hash(i + vec2(1.0, 0.0)), f.x), mix(Hash(i + vec2(0.0, 1.0)), Hash(i + 1.0), f.x), f.y);
}

void main() {
    HideBehindWorld();
    if (kind == 1) {
        color = vec4(0.45, 1.00, 0.95, params.x * strength);
        return;
    }
    if (kind == 2) {
        float side = 1.0 - abs(local.x * 2.0 - 1.0);
        vec3 tone = params.y < 0.62 ? vec3(0.45, 0.95, 1.00) : vec3(0.68, 0.50, 1.00);
        color = vec4(tone, params.x * smoothstep(0.0, 0.6, side) * pow(1.0 - local.y, 1.4) * strength);
        return;
    }
    // Sixteen pixels per block, like every texture.
    vec2 p = (floor(local * 16.0) + 0.5) / 16.0;
    vec2 halfSize = rect.zw;
    vec2 q = p / halfSize;
    float radius = length(q);
    float angle = atan(q.y, q.x);
    float twist = angle + 3.4 * log(radius + 0.18) - time * 0.55;
    vec2 swirl = vec2(cos(twist), sin(twist));
    float wave = 0.5 + 0.5 * sin(twist * 2.0 + 2.2 * Noise(p * 1.7 + swirl * 0.8 - time * 0.12));
    wave = 0.62 * wave + 0.38 * Noise(swirl * 1.6 + vec2(radius * 3.5 + time * 0.25, 7.0));
    vec3 tone = wave < 0.24 ? vec3(0.08, 0.02, 0.28) : (wave < 0.44 ? vec3(0.17, 0.07, 0.52)
            : (wave < 0.62 ? vec3(0.31, 0.11, 0.62) : (wave < 0.78 ? vec3(0.50, 0.17, 0.66) : vec3(0.55, 0.42, 0.80))));
    tone = mix(tone, vec3(0.20, 0.12, 0.78), 0.45 * (1.0 - smoothstep(0.0, 0.7, radius)));
    float alpha = 0.80 - 0.12 * step(wave, 0.44);
    // Single pixels that flash up.
    float spark = Hash(floor(local * 16.0) + floor(time * 2.0) * 17.0);
    tone = spark > 0.9988 ? vec3(0.95, 0.82, 1.00) : tone;
    vec2 edge = halfSize - abs(p);
    if (min(edge.x, edge.y) < 1.0 / 16.0) {
        tone = mix(tone, vec3(0.60, 0.46, 0.88), 0.45);
        alpha = 0.8;
    }
    color = vec4(tone, mix(alpha, 1.0, clamp(strength - 1.0, 0.0, 1.0)));
}
