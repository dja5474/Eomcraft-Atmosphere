#include "/tracefx/fx/common.glsl"
#include "/tracefx/fx/columns.glsl"

// Small pixel pictures that face the camera. What they do depends on the mode.
const int SNOW = 0;
const int SAND = 1;
const int DUST = 2;
const int SPLASH = 3;
const int END_SPARKS = 4;
const int NETHER_SPARKS = 5;
const int BURST = 6;
const int EMBER = 7;
const int ASH = 8;

uniform int mode;
uniform vec3 box;
uniform vec3 origin;
uniform int lap;
uniform vec3 right;
uniform vec3 up;
uniform vec3 anchor;
uniform vec3 extent;
uniform int seed;
uniform float age;
uniform float light;
uniform float strength;

out vec2 local;
flat out vec4 tint;
flat out int shape;

vec3 SparkColor(float pick) {
    return pick < 0.45 ? vec3(0.25, 0.95, 0.90) : (pick < 0.85 ? vec3(0.70, 0.45, 1.00) : vec3(0.95, 0.92, 1.00));
}

vec3 DustColor(float pick) {
    return pick < 0.35 ? vec3(0.95, 0.50, 0.90) : (pick < 0.60 ? vec3(0.35, 0.90, 1.00)
            : (pick < 0.80 ? vec3(0.65, 0.45, 1.00) : vec3(1.00, 0.95, 1.00)));
}

void main() {
    vec3 r = Random(gl_InstanceID, seed, 11 + mode);
    vec3 r2 = Random(gl_InstanceID, seed + 91, 29 + mode);
    vec3 rel = vec3(0.0);
    float size = 0.1;
    float alpha = 1.0;
    float turn = 0.0;
    vec3 sideways = right;
    vec3 upwards = up;
    tint = vec4(1.0);
    shape = 0;

    if (mode == SNOW || mode == SAND || mode == DUST) {
        rel = mod(r * box - origin + box * 0.5, box) - box * 0.5;
        float reach = length(rel / (box * 0.5));
        if (mode == DUST) {
            rel += 0.5 * sin(time * (0.2 + 0.3 * r2) + r2.zxy * TAU);
            float twinkle = 0.5 + 0.5 * sin(time * (1.0 + 2.5 * r2.x) + r2.y * TAU);
            alpha = twinkle * twinkle;
            size = mix(0.05, 0.17, r2.z * r2.z) * (0.6 + 0.4 * twinkle);
            tint.rgb = DustColor(r.x);
            shape = 10;
        } else {
            rel.xz += (mode == SNOW ? 0.35 : 0.8) * sin(time * (0.6 + r2.xy * 1.4) + r2.yz * TAU);
            vec2 column = Column(rel.xz);
            if (column.y != (mode == SNOW ? KIND_SNOW : KIND_SAND) || rel.y < column.x) {
                alpha = 0.0;
            }
            if (mode == SNOW) {
                size = mix(0.05, 0.15, r2.z * r2.z);
                shape = 1 + int(r2.y * 4.99);
                tint.rgb = mix(vec3(1.00, 0.95, 1.00), vec3(0.72, 0.82, 1.00), step(0.7, r2.x)) * light;
                alpha *= 0.9;
            } else {
                size = mix(0.03, 0.08, r2.z * r2.z);
                turn = time * (2.0 + 6.0 * r2.x) + r2.y * TAU;
                tint.rgb = mix(vec3(0.95, 0.80, 0.56), vec3(0.72, 0.52, 0.32), r2.x) * light;
                alpha *= 0.85;
            }
        }
        alpha *= (1.0 - smoothstep(0.7, 1.0, reach)) * smoothstep(0.4, 1.6, length(rel));
    } else if (mode == EMBER || mode == ASH) {
        rel = mod(r * box - origin + box * 0.5, box) - box * 0.5;
        rel += 0.6 * sin(time * (0.3 + 0.6 * r2) + r2.zxy * TAU);
        float reach = length(rel / (box * 0.5));
        alpha = (1.0 - smoothstep(0.7, 1.0, reach)) * smoothstep(0.5, 2.0, length(rel));
        // They tumble like bits of paper.
        vec3 spin = r2 * TAU + time * (0.4 + 1.2 * r.zxy);
        sideways = normalize(vec3(cos(spin.x), 0.6 * sin(spin.y), sin(spin.x)));
        upwards = normalize(cross(sideways, vec3(sin(spin.z), 0.8, cos(spin.z))));
        if (mode == EMBER) {
            bool pink = r2.x > 0.86;
            float flicker = 0.7 + 0.3 * sin(time * (2.0 + 5.0 * r2.y) + r2.z * TAU);
            size = mix(0.05, 0.17, r2.z * r2.z);
            tint.rgb = pink ? vec3(0.86, 0.40, 0.32) : mix(vec3(1.00, 0.76, 0.32), vec3(1.00, 0.88, 0.55), r2.y);
            alpha *= pink ? 0.7 : flicker;
            shape = r2.y < 0.6 ? 6 : 7;
        } else {
            size = r2.z < 0.5 ? 0.025 : mix(0.07, 0.18, r2.x * r2.x);
            tint.rgb = mix(vec3(0.34, 0.25, 0.24), vec3(0.46, 0.42, 0.40), r2.y);
            alpha *= 0.75;
            shape = r2.z < 0.5 ? 0 : 8;
        }
    } else if (mode == SPLASH) {
        // Five bits fly up from every place where a drop lands.
        int drop = gl_InstanceID / 5;
        float clock = time / 0.5 + Random(drop, 5, 5).x;
        int turnNumber = int(floor(clock));
        float life = fract(clock);
        vec3 place = Random(drop, turnNumber, 17);
        rel.xz = mod(place.xy * box.xz - origin.xz + box.xz * 0.5, box.xz) - box.xz * 0.5;
        vec2 column = Column(rel.xz);
        rel.y = column.x + 0.03;
        vec3 throwing = Random(gl_InstanceID, turnNumber, 23);
        float t = life * 0.5;
        float angle = throwing.x * TAU;
        rel += vec3(cos(angle) * 1.1, 1.6 + 1.2 * throwing.y, sin(angle) * 1.1) * t;
        rel.y -= 5.5 * t * t;
        size = mix(0.03, 0.07, throwing.z) * (1.0 - 0.5 * life);
        tint.rgb = mix(vec3(0.62, 0.78, 1.00), vec3(0.85, 0.94, 1.00), throwing.y) * light;
        alpha = column.y == KIND_RAIN ? 0.8 * (1.0 - life * life) : 0.0;
        alpha *= 1.0 - smoothstep(0.7, 1.0, length(rel.xz) / (box.x * 0.5));
    } else if (mode == END_SPARKS) {
        float clock = time / mix(2.5, 5.0, r.x) + r.y;
        int turnNumber = int(floor(clock));
        float life = fract(clock);
        vec3 place = Random(gl_InstanceID, turnNumber, 31 + seed);
        rel = anchor + vec3(place.x, 0.8 + life * mix(0.8, 3.0, place.z), place.y);
        rel.xz += 0.2 * sin(life * 5.0 + r2.xy * TAU);
        size = mix(0.05, 0.16, r2.z * r2.z);
        tint.rgb = SparkColor(fract(place.z * 7.0));
        alpha = smoothstep(0.0, 0.15, life) * (1.0 - smoothstep(0.6, 1.0, life));
        shape = 10;
    } else if (mode == NETHER_SPARKS) {
        float clock = time / mix(2.0, 4.0, r.x) + r.y;
        int turnNumber = int(floor(clock));
        float life = fract(clock);
        vec3 place = Random(gl_InstanceID, turnNumber, 37 + seed);
        float side = r.z < 0.5 ? -1.0 : 1.0;
        // extent points out of the portal, the other horizontal way runs along it.
        vec3 across = extent.zyx;
        rel = anchor + vec3(0.5, 0.0, 0.5) + across * (place.x - 0.5) + vec3(0.0, place.y, 0.0)
                + extent * side * (0.15 + 1.6 * life * place.z);
        rel.y += 0.35 * sin(life * 3.0 + r2.x * TAU);
        size = mix(0.035, 0.09, r2.z * r2.z);
        tint.rgb = mix(vec3(0.62, 0.30, 1.00), vec3(0.95, 0.75, 1.00), place.y);
        alpha = smoothstep(0.0, 0.2, life) * (1.0 - smoothstep(0.55, 1.0, life));
        shape = r2.y < 0.6 ? 6 : 0;
    } else {
        // An eye of ender was placed, or a portal has opened.
        float life = clamp(age / mix(0.7, 1.6, r.x), 0.0, 1.0);
        float angle = r.y * TAU;
        vec3 way = vec3(cos(angle) * r2.x, 1.0 + 1.4 * r2.y, sin(angle) * r2.x);
        rel = anchor + vec3(0.5, 0.9, 0.5) + extent * (r2.zxy - 0.5) + way * (1.0 - exp(-2.2 * life)) * 1.0;
        size = mix(0.05, 0.13, r2.z);
        tint.rgb = SparkColor(r.z);
        alpha = life >= 1.0 ? 0.0 : 1.0 - life * life;
        shape = 10;
    }
    alpha *= strength;
    if (alpha <= 0.004) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        local = vec2(0.0);
        return;
    }
    tint.a = alpha;
    vec2 corner = Corner() * 2.0 - 1.0;
    local = corner * 0.5 + 0.5;
    vec2 spun = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * corner;
    if (shape == 10) {
        size *= 1.8;
    }
    gl_Position = viewProj * vec4(rel + (sideways * spun.x + upwards * spun.y) * size, 1.0);
}
