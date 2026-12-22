#ifndef FLICKER_GLSL
#define FLICKER_GLSL

#include "/lib/common/hash.glsl"

uniform float flickerTime;

float FlickerWave(float seed) {
    float t = flickerTime;
    float n = 0.5 * sin(t * (8.3 + 2.0 * seed) + 6.2832 * seed)
            + 0.3 * sin(t * (14.9 + 3.0 * seed) + 1.3 + 9.1 * seed)
            + 0.2 * sin(t * (23.7 + 5.0 * seed) + 2.1 + 4.7 * seed);
    return 0.5 + 0.5 * n;
}

float HeldFlicker() {
    return 1.0 - 0.0022 * float(LIGHT_FLICKER) * FlickerWave(0.37);
}

float BlockFlicker(vec3 worldPos) {
    vec3 p = mod(worldPos, 1536.0) / 6.0 - 0.5;
    vec3 base = floor(p);
    vec3 f = p - base;
    f = f * f * (3.0 - 2.0 * f);
    float wave = 0.0;
    for (int i = 0; i < 8; i++) {
        ivec3 corner = ivec3(i & 1, (i >> 1) & 1, i >> 2);
        vec3 w = mix(1.0 - f, f, vec3(corner));
        wave += w.x * w.y * w.z * FlickerWave(HashUnit(HashBits(ivec3(base) + corner)));
    }
    return 1.0 - 0.0018 * float(LIGHT_FLICKER) * wave;
}

#endif
