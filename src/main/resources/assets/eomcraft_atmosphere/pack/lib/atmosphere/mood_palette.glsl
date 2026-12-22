#ifndef MOOD_PALETTE_GLSL
#define MOOD_PALETTE_GLSL

uniform sampler2D moodRamps;

const int MOOD_SKY_ZENITH = 0;
const int MOOD_SKY_HORIZON = 1;
const int MOOD_MOONLIT = 2;
const int MOOD_MOON_HALO = 3;
const int MOOD_CLOUD_TOP = 4;
const int MOOD_CLOUD_BOTTOM = 5;
const int MOOD_GRADE = 6;

vec3 MoodRamp(int row, float x) {
    float pos = clamp(x, 0.0, 1.0) * 7.0;
    float key = min(floor(pos), 6.0);
    vec3 a = texelFetch(moodRamps, ivec2(int(key) * 4 + 1, row), 0).rgb;
    vec3 b = texelFetch(moodRamps, ivec2(int(key) * 4 + 5, row), 0).rgb;
    return mix(a, b, pos - key);
}

vec3 MoodTone(vec3 color, vec3 tone) {
    const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
    return tone * (dot(color, luma) / max(dot(tone, luma), 1.0e-4));
}

#endif
