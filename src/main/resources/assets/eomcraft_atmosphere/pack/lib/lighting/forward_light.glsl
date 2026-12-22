#ifndef FORWARD_LIGHT_GLSL
#define FORWARD_LIGHT_GLSL

#include "/lib/lighting/natural_light.glsl"

#if !defined RC && (defined STYLE_LIGHT || defined SHADOW_BIOME_TINT)
#define FORWARD_STYLE_LIGHT
#include "/lib/common/biome_tint.glsl"
#include "/lib/lighting/style_light.glsl"
#endif

#if NIGHT_DARKNESS > 0
float NightSkyKeep(float skyLevel) {
    float night = 1.0 - smoothstep(-0.10, 0.25, SunPathSun().y);
    return 1.0 - 0.0085 * float(NIGHT_DARKNESS) * night * smoothstep(0.35, 0.95, skyLevel);
}
#endif

vec3 ForwardLight(vec3 light, vec3 skyLight, vec3 sunFactor, bool styled, float skyLevel, float blockCoord) {
    vec3 skyPart = skyLight * sunFactor;
#if NIGHT_DARKNESS > 0
    skyPart *= NightSkyKeep(skyLevel);
#endif
    vec3 blockPart = max(light - skyLight, 0.0);
#ifdef BLOCK_LIGHT_GLSL
    if (forwardBlockSet) {
        blockPart = BlockLightSurface(blockPart, skyLevel);
    }
#endif
    vec3 total = skyPart + blockPart;
    if (styled) {
        total = NaturalCaveFloor(total, skyLevel, blockCoord);
    }
#ifdef FORWARD_STYLE_LIGHT
    if (styled) {
        float skyValue = dot(skyPart, STYLE_LUMA);
        total *= StyleLightRatio(vec3(skyValue) + blockPart, blockPart,
                                 skyValue + max(blockPart.r, max(blockPart.g, blockPart.b)));
    }
#endif
    return total;
}

#endif
