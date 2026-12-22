#ifndef DUST_EVENT_GLSL
#define DUST_EVENT_GLSL

#include "/lib/common/biome_tint.glsl"
#include "/lib/common/overworld.glsl"

uniform float dustStormCycle;
#ifdef WEATHER_SANDSTORM
uniform float sandstormCycle;
#endif

float DustAmount() {
    if (!IsOverworldSky()) {
        return 0.0;
    }
#ifdef WEATHER_SANDSTORM
    return clamp(airClimateWarm, 0.0, 1.0) * max(dustStormCycle, sandstormCycle);
#else
    return clamp(airClimateWarm, 0.0, 1.0) * dustStormCycle;
#endif
}

#endif
