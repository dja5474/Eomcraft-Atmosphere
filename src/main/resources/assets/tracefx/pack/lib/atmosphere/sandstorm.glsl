#ifndef SANDSTORM_GLSL
#define SANDSTORM_GLSL

const vec2 WIND_DIRECTION = vec2(0.894, 0.447);

#include "/lib/common/biome_tint.glsl"
#include "/lib/common/overworld.glsl"

#ifdef WEATHER_BLIZZARD
float BlizzardAmount() {
    return IsOverworldSky() ? clamp(blizzardAmount, 0.0, 1.0) : 0.0;
}
#else
float BlizzardAmount() {
    return 0.0;
}
#endif

#ifdef WEATHER_SANDSTORM
#include "/lib/atmosphere/dust_event.glsl"

const float STORM_HAZE_DENSITY = 16.0;

#if defined TRACE_END
const float stormAmount = 0.0;
#else
uniform float stormAmount;
#endif

float StormAmount() {
    return stormAmount;
}

vec3 StormOchre() {
    return mix(vec3(0.86, 0.72, 0.48), vec3(0.72, 0.42, 0.20), clamp(airBiomeBadlands, 0.0, 1.0));
}
#else
float StormAmount() {
    return 0.0;
}
#endif

#endif
