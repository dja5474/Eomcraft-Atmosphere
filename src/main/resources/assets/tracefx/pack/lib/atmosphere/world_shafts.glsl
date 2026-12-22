#ifndef WORLD_SHAFTS_GLSL
#define WORLD_SHAFTS_GLSL

const float SHAFT_REACH = clamp(shadowDistance - 0.5 * shadowIntervalSize - 1.0, 1.0, 64.0);

uniform ivec2 eyeBrightness;

float ShaftSkyLight() {
    return float(min(eyeBrightness.y, eyeBrightnessSmooth.y)) / 240.0;
}

#ifdef SHAFTS_FROXELS
#include "/lib/atmosphere/air_froxels.glsl"
#endif

ivec2 ShaftGrid(ivec2 screen) {
#ifdef SHAFTS_FROXELS
    return ivec2(AIR_FROXEL_X, AIR_FROXEL_Y);
#else
    return max(screen / 2, ivec2(1));
#endif
}

ivec2 ShaftHistoryOffset(int frame, ivec2 grid) {
    return ivec2((frame & 1) * grid.x, 0);
}

float ShaftDepthWeight(float gap) {
    float distanceRatio = max(-gap, 2.0 * gap);
    return max(1.0 - distanceRatio * distanceRatio, 0.0);
}

float ShaftLightShare(vec3 light) {
    if (!IsOverworldSky() || isEyeInWater != 0) {
        return 0.0;
    }
    bool isSun = sunAngle <= 0.5;
#ifdef MOON_GODRAYS
    float share = isSun ? 1.0 : 2.0 * clamp(float(MOON_GODRAY_STRENGTH), 0.0, 1.0);
#else
    float share = isSun ? 1.0 : 0.0;
#endif
    return share * smoothstep(-0.02, 0.10, light.y) * smoothstep(0.02, 0.30, ShaftSkyLight())
         * (1.0 - 0.8 * rainStrength) * (1.0 - 0.8 * StormAmount());
}

vec3 ShaftColor(vec3 dir) {
    vec3 light = SunPathLight();
    float share = ShaftLightShare(light);
    bool isSun = sunAngle <= 0.5;
    float toLight = max(dot(dir, light), 0.0);
    toLight *= toLight * toLight;
    float phase = 0.12 + 0.88 * toLight * toLight;
    vec3 tone = isSun
        ? mix(vec3(1.00, 0.52, 0.28), vec3(1.00, 0.93, 0.85), smoothstep(0.02, 0.35, light.y))
        : vec3(0.30, 0.40, 0.65) * 0.35;
    return tone * (phase * share * smoothstep(-0.65, -0.15, dir.y) * 8.0 * float(WORLD_SHAFT_STRENGTH));
}

float ShaftBeam(float lit, float reach) {
    float shade = 1.0 - lit;
    float shade2 = shade * shade;
    return lit * shade2 * shade2 * shade * (1.0 - smoothstep(0.55, 0.85, lit)) * smoothstep(2.0, 7.0, reach);
}

float ShaftSegment(float t0, float t1, float visibility, inout float litLength) {
    float reach = min(t1, SHAFT_REACH);
    litLength += visibility * max(reach - t0, 0.0);
    return ShaftBeam(clamp(litLength / max(reach, 1.0e-4), 0.0, 1.0), reach);
}

#endif
