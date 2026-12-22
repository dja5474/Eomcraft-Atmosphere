#ifndef LIGHTMAP_GLSL
#define LIGHTMAP_GLSL

#include "/lib/common/overworld.glsl"

uniform sampler2D lightmap;

vec4 LightmapNether(vec2 coord, vec4 stored) {
    if (!IsNether()) {
        return stored;
    }
    vec3 ambient = texture(lightmap, vec2(0.5 / 16.0, coord.y)).rgb;
    float ambientPeak = max(ambient.r, max(ambient.g, ambient.b));
    float peak = max(stored.r, max(stored.g, stored.b));
    vec3 torch = vec3(1.0, (peak * 0.6 + 0.4) * 0.6 + 0.4, peak * peak * 0.6 + 0.4);
    return vec4(mix(vec3(ambientPeak), ambient, 0.2) + torch * max(peak - ambientPeak, 0.0), stored.a);
}

vec4 LightmapAt(vec2 coord) {
    return LightmapNether(coord, texture(lightmap, coord));
}

vec4 LightmapAtChecked(vec2 coord) {
    vec4 stored = texture(lightmap, coord);
    if (coord.x > 0.95 && max(stored.r, max(stored.g, stored.b)) < 0.05) {
        return vec4(1.0);
    }
    return LightmapNether(coord, stored);
}

#endif
