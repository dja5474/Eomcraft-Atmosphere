#include "/tracefx/fx/common.glsl"

// kind 0: a bubble, 1: a ring that runs over the lava, 2: drops thrown out of a burst bubble.
uniform int kind;
uniform vec3 anchor;
uniform vec3 right;
uniform vec3 up;
uniform float size;
uniform float age;
uniform float life;
uniform int seed;

out vec2 local;
flat out vec4 params;

void main() {
    vec2 corner = Corner() * 2.0 - 1.0;
    local = corner;
    vec3 at = anchor;
    params = vec4(1.0);
    if (kind == 0) {
        float grown = clamp(age / life, 0.0, 1.0);
        // It swells for a moment before it bursts.
        float now = size * (0.35 + 0.65 * smoothstep(0.0, 0.7, grown)) * (1.0 + 0.12 * smoothstep(0.88, 1.0, grown));
        at.y += now * mix(-0.9, 0.55, smoothstep(0.0, 0.8, grown));
        at += (right * corner.x + up * corner.y) * now;
        params = vec4(min(grown * 8.0, 1.0), 0.0, 0.0, 0.0);
    } else if (kind == 1) {
        float along = clamp(age / 1.5, 0.0, 1.0);
        float reach = (0.30 + size * 1.7) * (0.35 + 0.65 * sqrt(along)) + 0.1;
        at += vec3(corner.x * reach, 0.012, corner.y * reach);
        params = vec4(1.0 - along * along, reach, 0.0, 0.0);
    } else {
        vec3 r = Random(gl_InstanceID, seed, 53);
        vec3 r2 = Random(gl_InstanceID, seed, 59);
        float t = age;
        float angle = r.x * TAU;
        float speed = mix(0.5, 1.5, r.y) * (0.6 + size);
        at += vec3(cos(angle) * speed, mix(3.0, 5.2, r.z) * (0.45 + size), sin(angle) * speed) * t;
        at.y -= 4.2 * t * t;
        float now = mix(0.45, 0.85, r2.x) * (0.07 + 0.38 * size) * (1.0 - 0.6 * smoothstep(0.5, 1.5, age));
        float alpha = 1.0 - smoothstep(1.0, 1.5, age);
        if (at.y < anchor.y - now) {
            alpha = 0.0;
        }
        at += (right * corner.x + up * corner.y) * now;
        params = vec4(alpha, r2.y, 0.0, 0.0);
    }
    gl_Position = viewProj * vec4(at, 1.0);
}
