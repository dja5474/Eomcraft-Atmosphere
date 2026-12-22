#include "/tracefx/fx/depth.glsl"

uniform int kind;

in vec2 local;
flat in vec4 params;
out vec4 color;

void main() {
    HideBehindWorld();
    if (kind == 0) {
        vec2 p = (floor(local * 12.0) + 0.5) / 12.0;
        float r = length(p);
        if (r > 1.0) {
            discard;
        }
        float light = 1.0 - smoothstep(0.0, 0.9, length(p - vec2(0.18, 0.22)));
        vec3 tone = mix(vec3(0.98, 0.55, 0.10), vec3(1.00, 0.84, 0.30), floor(light * 4.0 + 0.5) / 4.0);
        color = vec4(mix(tone, vec3(1.00, 0.95, 0.62), step(0.9, light)), params.x * mix(0.95, 0.82, r));
    } else if (kind == 1) {
        // Pixels as big as those of the lava.
        vec2 p = (floor(local * params.y * 16.0) + 0.5) / 16.0;
        float gap = params.y - 0.08 - length(p);
        if (gap < 0.0 || gap > 0.085) {
            discard;
        }
        color = vec4(1.00, 0.68, 0.20, 0.85 * params.x);
    } else {
        ivec2 p = abs(ivec2(floor(local * 3.999)));
        if (p.x + p.y > 5) {
            discard;
        }
        int far = max(p.x, p.y);
        vec3 tone = far > 2 || p.x + p.y > 4 ? vec3(1.00, 0.52, 0.08) : (far > 0 ? vec3(1.00, 0.72, 0.24) : vec3(1.00, 0.86, 0.38));
        color = vec4(tone, params.x * 0.92);
    }
}
