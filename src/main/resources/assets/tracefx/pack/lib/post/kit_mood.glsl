#ifndef KIT_MOOD_GLSL
#define KIT_MOOD_GLSL

#include "/lib/settings.glsl"
#include "/lib/common/hash.glsl"

uniform float viewWidth;
uniform float viewHeight;
uniform float frameTimeCounter;
uniform float darknessFactor;
uniform float darknessLightFactor;

float MoodRadius(ivec2 pixel) {
    vec2 size = vec2(viewWidth, viewHeight);
    vec2 offset = (vec2(pixel) + 0.5 - 0.5 * size) / (0.5 * size.y);
    return length(offset) / length(vec2(size.x / size.y, 1.0));
}

vec3 ApplyDarknessPulse(vec3 color, float radius) {
    if (darknessFactor <= 0.0) {
        return color;
    }
    float pulse = clamp(darknessLightFactor / max(0.45 * darknessFactor, 1.0e-3), 0.0, 1.0);
    float edge = smoothstep(0.05, 0.95, radius);
    return color * (1.0 - darknessFactor * mix(0.15, 0.90, edge) * (0.5 + 0.5 * pulse));
}

vec3 ApplyFilmGrain(vec3 color, ivec2 pixel) {
    uint bits = HashBits(ivec3(pixel >> 1, int(frameTimeCounter * 24.0)));
    float grain = HashUnit(bits) + HashUnit(bits >> 16u) - 1.0;
    float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float amount = 0.01 * float(FILM_GRAIN) * (0.02 + 0.10 * sqrt(max(lum, 0.0)) * (1.0 - lum));
    return clamp(color + grain * amount, 0.0, 1.0);
}

vec3 ApplyScreenMood(vec3 color, ivec2 pixel) {
    float radius = MoodRadius(pixel);
    color = ApplyDarknessPulse(color, radius);
#if VIGNETTE > 0
    float shade = smoothstep(0.25, 1.05, radius);
    color *= 1.0 - 0.006 * float(VIGNETTE) * shade * shade;
#endif
#if FILM_GRAIN > 0
    color = ApplyFilmGrain(color, pixel);
#endif
    return color;
}

#endif
