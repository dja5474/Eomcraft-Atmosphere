#ifndef MOTES_GATE_GLSL
#define MOTES_GATE_GLSL

#include "/lib/common/overworld.glsl"
#include "/lib/common/sun_path.glsl"
#include "/lib/common/biome_tint.glsl"
#include "/lib/atmosphere/sky_tint.glsl"

int MotesActiveMask() {
    if (isEyeInWater != 0) {
        return 0;
    }
    int mask = 0;
#ifdef BIOME_MOTES
    if (IsEnd()) {
#ifdef FX_END_DUST
        return 0;
#endif
        return 1;
    }
#endif
    if (!IsOverworldSky()) {
        return 0;
    }
#ifdef BIOME_MOTES
    float day = smoothstep(-0.10, 0.20, SunPathSun().y);
    float skyAccess = SkyWeatherShown();
    float flower = clamp(airBiomeFlower, 0.0, 1.0);
    float cherry = clamp(airBiomeCherry, 0.0, 1.0);
    float dryDay = day * (1.0 - rainStrength) * skyAccess;
    if (min(flower + cherry, 1.0) * dryDay > 0.02) {
#if defined RC || GROUND_MAP_ACTIVE == 1
        if (float(POLLEN_DENSITY) > 0.0) {
            mask |= 2;
        }
#endif
        if (cherry * dryDay > 0.02) {
            mask |= 4;
        }
    }
    if (clamp(airBiomeSwamp, 0.0, 1.0) * (1.0 - day) * (1.0 - rainStrength) > 0.02) {
        mask |= 8;
    }
#endif
#ifdef ATMOSPHERE_CAVE_DUST
    if (1.0 - smoothstep(0.15, 0.6, float(eyeBrightnessSmooth.y) / 240.0) > 0.02) {
        mask |= 16;
    }
#endif
    return mask;
}

#endif
