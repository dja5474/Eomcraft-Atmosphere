#ifndef MORNING_MIST_GLSL
#define MORNING_MIST_GLSL

#include "/lib/common/biome_tint.glsl"
#include "/lib/common/world_time.glsl"
#include "/lib/atmosphere/haze_light.glsl"

float MorningMistAmount() {
    if (!IsOverworldSky()) {
        return 0.0;
    }
    float t = float(worldTime % 24000);
    float dawn = t > 12000.0 ? smoothstep(22000.0, 23600.0, t)
                             : 1.0 - smoothstep(800.0, 3200.0, t);
    return dawn * (1.0 - clamp(airClimateWarm, 0.0, 1.0)) * (1.0 - rainStrength);
}

vec3 ApplyMorningMist(vec3 color, ScenePixel sp, float reach) {
    float mist = MorningMistAmount();
    if (mist <= 0.0 || isEyeInWater != 0) {
        return color;
    }
    float span = min(reach, HAZE_SKY_REACH);
    float y0 = gbufferModelViewInverse[3].y + cameraPosition.y;
    float depth = 6.0 * mist * AIR_BASE_DENSITY * float(ATMOSPHERE_DENSITY)
                * AirLayerDepth(y0, y0 + sp.direction.y * span, span, 62.0, 10.0);
    return mix(color, vec3(0.92, 0.94, 0.97) * HazeLight(sp.direction, 0.40), 1.0 - exp(-depth));
}

#endif
