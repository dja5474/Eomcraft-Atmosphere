#include "/lib/settings.glsl"
#include "/lib/common/sun_path.glsl"
#include "/lib/post/kit_settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const vec2 workGroupsRender = vec2(0.5, 0.5);

#ifdef WEATHER_FX_COMPUTE
layout(rgba8) uniform image2D colorimg14;

uniform sampler2D colortex0;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
#ifdef DUST_PUFFS
uniform sampler2D rcLightmap;
#endif
#if defined ATMOSPHERE_VOLUMETRIC && defined AIR_FROXELS
uniform sampler3D airFroxelSampler;
#endif
uniform float viewWidth;
uniform float viewHeight;
uniform float far;
uniform float fogEnd;
uniform float frameTimeCounter;
uniform float thunderStrength;
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
#ifndef SHADOWS
#define RAIN_STRENGTH_UNIFORM
uniform float rainStrength;
uniform vec3 sunPosition;
uniform vec3 upPosition;
#define CAMERA_POSITION_UNIFORM
uniform vec3 cameraPosition;
#endif
uniform vec3 fogColor;
uniform vec3 skyColor;

#ifdef OUTLINE_PARTICLES
#define OUTLINE_DEPTH_TEXTURE depthtex0
#else
#define OUTLINE_DEPTH_TEXTURE depthtex1
#endif

#include "/lib/common/biome_tint.glsl"
#include "/lib/atmosphere/sandstorm.glsl"
#include "/lib/lighting/shadows.glsl"
#include "/lib/water/water.glsl"
#include "/lib/outline/outline.glsl"
#define SCENE_NO_CLOUDS
#include "/lib/atmosphere/atmosphere.glsl"
#include "/lib/atmosphere/dust_event.glsl"
#if defined ATMOSPHERE_VOLUMETRIC && defined AIR_FROXELS
#include "/lib/atmosphere/air_froxels.glsl"

vec4 WeatherAirUpTo(ivec2 pixel, float distance) {
    if (!(IsOverworldSky() || IsNether()) || isEyeInWater == 1 || isEyeInWater == 2) {
        return vec4(0.0, 0.0, 0.0, 1.0);
    }
    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    return texture(airFroxelSampler, AirFroxelCoord(uv, distance));
}
#endif

#ifdef DUST_PUFFS
#include "/lib/lighting/forward_light.glsl"
#include "/lib/atmosphere/dust_puffs.glsl"

vec3 WeatherDustPuffLight(vec3 playerPos, out float sunShare) {
    vec3 sky = texture(rcLightmap, vec2(0.5 / 16.0, 15.5 / 16.0)).rgb;
    vec3 sun = vec3(1.0);
    sunShare = 1.0;
#ifdef SHADOWS
    sun = SunShadowFactor(playerPos, vec3(0.0, 1.0, 0.0), 1.0, 1.0, 1.0);
    sunShare = clamp(dot(sun, vec3(1.0 / 3.0)), 0.0, 1.0);
#ifdef HDR
    sun = SunHdrFactor(sun, 1.0, 1.0, 1.0);
#endif
#endif
    return ForwardLight(sky, sky, sun, true, 1.0, 0.0);
}
#endif

#if defined WEATHER_SANDSTORM || defined WEATHER_BLIZZARD
#include "/lib/atmosphere/wind.glsl"
#endif
#endif

void main() {
#ifdef WEATHER_FX_COMPUTE
    if (!IsOverworldSky() || isEyeInWater != 0) {
        return;
    }
    float skyAccess = smoothstep(0.15, 0.85, float(eyeBrightnessSmooth.y) / 240.0);
    float puffCalm = 0.0;
#ifdef DUST_PUFFS
    float warm = clamp(airClimateWarm, 0.0, 1.0);
    TraceWind wind;
    if (warm > 0.0 && skyAccess > 0.0) {
        wind = GetTraceWind(frameTimeCounter, rainStrength, thunderStrength);
        float windy = warm * smoothstep(1.0, 2.0, wind.strength);
        puffCalm = max(DustAmount(), windy) * float(DESERT_DUST_PUFFS) * 0.01 * skyAccess;
    }
#endif
    float storm = StormAmount();
    float blizzard = BlizzardAmount();
    bool weatherOn = skyAccess > 0.0 && (puffCalm > 0.0 || storm > 0.0 || blizzard > 0.0);
    if (!weatherOn) {
        return;
    }

    ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
    ivec2 halfSize = max(ivec2(floor(vec2(viewWidth, viewHeight) * 0.5)), ivec2(1));
    if (cell.x >= halfSize.x || cell.y >= halfSize.y) {
        return;
    }
    ivec2 pixel = cell * 2;
    ivec2 storeAt = cell + ivec2(halfSize.x, 0);
    ScenePixel sp = ReadScenePixel(pixel);
    if (sp.depth >= 0.0 && sp.depth < 0.56) {
        imageStore(colorimg14, storeAt, vec4(0.0));
        return;
    }

    float reach = sp.sky ? 1.0e4 : sp.distance;
    vec3 premul = vec3(0.0);
    float trans = 1.0;

#ifdef DUST_PUFFS
    if (puffCalm > 0.0) {
        DustPuff puff;
        puff.t = 1.0e10;
        PuffLayer layer = PuffLayer(wind.drift * float(DESERT_DUST_WIND), min(0.6 * puffCalm, 1.0), wind.clock);
        if (DustPuffWalk(sp.direction, reach, layer, wind.direction, puff)) {
            ScenePixel at = sp;
            at.sky = false;
            at.distance = puff.t;
            at.playerPos = puff.playerPos;
            float sunShare;
            vec3 light = WeatherDustPuffLight(puff.playerPos, sunShare);
            float tone = 1.0 + (puff.tone - 1.0) * mix(0.35, 1.0, sunShare);
            vec3 puffColor = ApplyFog(DustPuffAlbedo(puff) * tone * light, at);
#if defined ATMOSPHERE_VOLUMETRIC && defined AIR_FROXELS
            vec4 air = WeatherAirUpTo(pixel, puff.t);
            puffColor = puffColor * air.a + air.rgb;
#endif
            reach = puff.t;
            float a = clamp(float(DESERT_DUST_OPACITY) * puff.alpha, 0.0, 1.0);
            premul = premul * (1.0 - a) + puffColor * a;
            trans *= (1.0 - a);
        }
    }
#endif

#if defined WEATHER_SANDSTORM || defined WEATHER_BLIZZARD
    if (storm > 0.0 || blizzard > 0.0) {
        float day = smoothstep(-0.18, 0.16, SunElevation());
#ifdef WEATHER_SANDSTORM
        if (storm > 0.0) {
            vec3 sand = StormOchre() * mix(0.25, 1.0, day);
            float a = clamp(WindSandStreaks(sp.direction, reach, storm) * skyAccess * 0.7, 0.0, 1.0);
            premul = premul * (1.0 - a) + (sand * 0.9) * a;
            trans *= (1.0 - a);
        }
#endif
#ifdef WEATHER_BLIZZARD
        if (blizzard > 0.0) {
            vec3 snow = mix(vec3(0.42, 0.48, 0.60), vec3(0.90, 0.94, 1.00), day);
            float a1 = clamp(WindSandStreaks(sp.direction, reach, blizzard) * skyAccess * 0.6, 0.0, 1.0);
            premul = premul * (1.0 - a1) + snow * a1;
            trans *= (1.0 - a1);
            float a2 = clamp(StormGrains(sp.direction, reach, blizzard) * skyAccess, 0.0, 1.0);
            premul = premul * (1.0 - a2) + (snow * 1.08) * a2;
            trans *= (1.0 - a2);
        }
#endif
    }
#endif

    float cover = clamp(1.0 - trans, 0.0, 1.0);
    if (cover <= 0.0) {
        imageStore(colorimg14, storeAt, vec4(0.0));
        return;
    }
    vec3 combined = premul / cover;
    imageStore(colorimg14, storeAt, vec4(clamp(combined * 0.5, 0.0, 1.0), cover));
#endif
}
