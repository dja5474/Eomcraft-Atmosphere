#include "/tracefx/fx/common.glsl"

// One quad per portal block. kind 0: the side of a Nether portal, 1: the glow on an End portal, 2: light above it.
uniform int kind;
uniform vec3 anchor;
uniform vec3 out3;
uniform vec4 rect;
uniform int seed;

out vec2 local;
flat out vec4 params;

void main() {
    vec2 corner = Corner();
    vec3 at;
    params = vec4(0.0);
    if (kind == 0) {
        vec3 across = abs(out3.zyx);
        at = anchor + vec3(0.5, corner.y, 0.5) + across * (corner.x - 0.5) + out3 * 0.127;
        // Where this is in the whole portal, from its middle, in blocks.
        local = rect.xy + corner;
    } else if (kind == 1) {
        at = anchor + vec3(corner.x, 0.765, corner.y);
        local = corner;
        float wave = 0.5 + 0.5 * sin(time * 0.9 + float(seed % 61) * 1.7);
        params.x = 0.05 + 0.20 * wave * wave;
    } else {
        vec3 r = Random(gl_InstanceID, seed, 41);
        vec3 r2 = Random(gl_InstanceID, seed, 43);
        vec3 foot = anchor + vec3(r.x, 0.75, r.y);
        vec3 side = normalize(vec3(foot.z, 0.0, -foot.x) + vec3(1.0e-4));
        float height = mix(1.6, 4.2, r.z);
        at = foot + side * (corner.x - 0.5) * mix(0.10, 0.30, r2.x) + vec3(0.0, corner.y * height, 0.0);
        local = corner;
        float pulse = 0.5 + 0.5 * sin(time * (0.4 + 0.5 * r2.y) + r2.z * TAU);
        params = vec4(0.12 + 0.24 * pulse, fract(r2.x * 9.0), 0.0, 0.0);
    }
    gl_Position = viewProj * vec4(at, 1.0);
}
