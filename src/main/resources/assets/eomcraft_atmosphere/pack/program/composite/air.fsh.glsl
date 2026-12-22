#include "/lib/settings.glsl"

uniform sampler2D depthtex0;
uniform float viewWidth;
uniform float viewHeight;
uniform int isEyeInWater;
#include "/lib/common/world_time.glsl"
uniform float frameTimeCounter;
uniform float thunderStrength;
uniform ivec2 eyeBrightnessSmooth;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform vec3 skyColor;
uniform vec3 fogColor;
#ifndef SHADOWS
uniform vec3 cameraPosition;
uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform vec3 upPosition;
uniform float rainStrength;
#endif
#include "/lib/common/biome_tint.glsl"
uniform float far;
uniform float fogEnd;

#include "/lib/lighting/shadows.glsl"
#include "/lib/common/overworld.glsl"
#include "/lib/water/water.glsl"
#include "/lib/atmosphere/sky.glsl"
#ifdef FLOOD_ACTIVE
uniform sampler3D rcFloodSampler;
#endif
#include "/lib/atmosphere/fog.glsl"
#include "/lib/atmosphere/air.glsl"

/*
const int colortex11Format = RGBA16F;
*/

/* RENDERTARGETS: 11 */
layout(location = 0) out vec4 atmosphere;

float GradientNoise(ivec2 p) {
    return fract(52.9829189 * fract(dot(vec2(p), vec2(0.06711056, 0.00583715))));
}

void main() {
    vec2 halfSize = floor(vec2(viewWidth, viewHeight) * 0.5);
    if (gl_FragCoord.x >= halfSize.x || gl_FragCoord.y >= halfSize.y) {
        atmosphere = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
    if (!(IsOverworldSky() || IsNether()) || isEyeInWater == 1 || isEyeInWater == 2) {
        atmosphere = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
    ivec2 low = ivec2(gl_FragCoord.xy);
    ivec2 pixel = min(low * 2, ivec2(viewWidth, viewHeight) - 1);
    float depth = texelFetch(depthtex0, pixel, 0).r;
    bool sky = depth >= 1.0 - 1.0e-6;
    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    vec4 view = gbufferProjectionInverse * vec4(vec3(uv, sky ? 1.0 : depth) * 2.0 - 1.0, 1.0);
    vec3 viewPos = view.xyz / view.w;
    vec3 dir = normalize(mat3(gbufferModelViewInverse) * viewPos);
    float surfaceDistance = sky ? AIR_MARCH_DISTANCE : length(viewPos);
    float fog = sky ? 1.0 : (IsNether() ? VanillaFogAmount(surfaceDistance) : FogAmountAt(dir * surfaceDistance));
    float marchDistance = mix(surfaceDistance, AIR_MARCH_DISTANCE, fog);

    atmosphere = AirMarch(dir, marchDistance, GradientNoise(low));
}
