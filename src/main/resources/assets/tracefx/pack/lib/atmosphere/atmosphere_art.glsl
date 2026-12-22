#ifndef ATMOSPHERE_ART_GLSL
#define ATMOSPHERE_ART_GLSL

uniform sampler2D atmosphereRamps;

const float RAMP_DUST_DESERT = 0.0;
const float RAMP_DUST_BADLANDS = 1.0;
const float RAMP_CLOUD_TOP = 2.0;
const float RAMP_CLOUD_BOTTOM = 3.0;
const float RAMP_ANIME_LIGHT = 6.0;
const float RAMP_ANIME_SHADE = 7.0;
const float RAMP_ANIME_DEEP = 8.0;
const float RAMP_MOON_HALO = 9.0;
const float RAMP_MOONLIT = 10.0;
const float RAMP_NETHER_SKY = 11.0;

vec3 AtmosphereRamp(float row, float x) {
    vec2 size = vec2(textureSize(atmosphereRamps, 0));
    vec2 uv = vec2(clamp(x, 0.0, 1.0) * (size.x - 1.0) + 0.5, row + 0.5) / size;
    return textureLod(atmosphereRamps, uv, 0.0).rgb;
}

float SunRampPosition(float elevation) {
    return (elevation + 0.30) / 0.90;
}

ivec2 ArtTexel(vec2 position, ivec2 size) {
    return ivec2(mod(floor(position), vec2(size)));
}

#endif
