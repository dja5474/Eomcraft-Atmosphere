#include "/lib/settings.glsl"
#include "/lib/common/sun_path.glsl"

#define KIT_BLOOM_SOURCE_MASK

uniform float viewWidth;
uniform float viewHeight;
#include "/lib/post/kit_bloom.glsl"

#include "/lib/common/overworld.glsl"
uniform sampler2D depthtex0;
uniform int isEyeInWater;
uniform float far;
uniform float fogEnd;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform float rainStrength;
uniform float frameTimeCounter;
uniform ivec2 eyeBrightnessSmooth;
uniform vec3 skyColor;
uniform vec3 fogColor;
#include "/lib/atmosphere/fog.glsl"
#include "/lib/water/water.glsl"
#include "/lib/atmosphere/sky.glsl"

uniform sampler2D colortex0;

in vec2 texcoord;

/* RENDERTARGETS: 1 */
layout(location = 0) out vec3 bloomColor;

void main() {
#ifndef BLOOM
    bloomColor = vec3(0.0);
#else
    vec2 screenUv = texcoord;
    ivec2 screenPixel = clamp(ivec2(screenUv * vec2(viewWidth, viewHeight)),
                              ivec2(0), max(ivec2(int(viewWidth), int(viewHeight)) - ivec2(1), ivec2(0)));
    float centerDepth = texelFetch(depthtex0, screenPixel, 0).r;
    float skyVisibility = 1.0;
    if (centerDepth >= 1.0 - 1.0e-6) {
        skyVisibility = isEyeInWater == 1 ? 0.12 : 0.0;
        if (IsOverworldSky() && isEyeInWater == 0) {
            vec4 farPoint = gbufferProjectionInverse * vec4(screenUv * 2.0 - 1.0, 1.0, 1.0);
            vec3 viewDir = normalize(farPoint.xyz / farPoint.w);
            vec3 sunView = SunPathSun() * mat3(gbufferModelViewInverse);
            float sun = smoothstep(0.94, 0.99, dot(viewDir, sunView));
            float moon = smoothstep(0.975, 0.995, -dot(viewDir, sunView));
#ifdef HDR
            kitBloomSun = sun > 0.0;
            sun *= 0.50;
#endif
            skyVisibility = max(sun, moon * 0.5);
            if (skyVisibility > 0.0) {
                vec3 sky = clamp(VisibleSkyColor(mat3(gbufferModelViewInverse) * viewDir), 0.0, 1.0);
                kitBloomSkyLuma = RGBToLuminance(sky);
            }
        }
    } else if (isEyeInWater != 1) {
        vec4 view = gbufferProjectionInverse
                  * vec4(vec3(screenUv, centerDepth) * 2.0 - 1.0, 1.0);
        vec3 playerPos = mat3(gbufferModelViewInverse) * (view.xyz / view.w);
        skyVisibility = IsOverworldSky() ? 1.0 - FogAmountAt(playerPos)
                                         : 1.0 - VanillaFogAmount(length(playerPos));
    }
    if (isEyeInWater == 2) {
        vec4 view = gbufferProjectionInverse
                  * vec4(vec3(screenUv, min(centerDepth, 1.0 - 1.0e-6)) * 2.0 - 1.0, 1.0);
        skyVisibility *= 1.0 - InLavaFogAmount(length(view.xyz / view.w));
    }
    if (skyVisibility <= 0.0) {
        bloomColor = vec3(0.0);
        return;
    }
    vec3 underwater = vec3(1.0);
#ifdef UNDERWATER_EFFECT
    if (isEyeInWater == 1 && centerDepth < 1.0 - 1.0e-6) {
        vec4 view = gbufferProjectionInverse * vec4(vec3(screenUv, centerDepth) * 2.0 - 1.0, 1.0);
        float radius = length(view.xyz / view.w);
        float daylight = WaterGlobalDaylight(SunPathSun(), vec3(0.0, 1.0, 0.0));
        underwater = UnderwaterExtinction(radius, daylight)
                   * (1.0 - UnderwaterFogAmount(radius, UnderwaterEyeDaylight(daylight, eyeBrightnessSmooth)));
    }
#endif
#ifdef WEATHER_SANDSTORM
    kitBloomWhitesFloor = StormAmount() * smoothstep(0.15, 0.85, float(eyeBrightnessSmooth.y) / 240.0);
#endif
    bloomColor = kitBrightExtract(colortex0, screenUv)
               * skyVisibility * underwater;
#endif
}
