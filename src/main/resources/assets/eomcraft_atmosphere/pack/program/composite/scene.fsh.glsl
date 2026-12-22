#include "/lib/settings.glsl"
#include "/lib/common/sun_path.glsl"
#include "/lib/post/kit_settings.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
#if !defined HDR || defined SCENE_CLOUDS_COMPUTE || defined WEATHER_FX_COMPUTE
uniform sampler2D colortex14;
#endif
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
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
uniform mat4 gbufferModelViewInverse;

#ifdef OUTLINE_PARTICLES
#define OUTLINE_DEPTH_TEXTURE depthtex0
#else
#define OUTLINE_DEPTH_TEXTURE depthtex1
#endif

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 sceneOutput;

#ifdef SCENE_CLOUDS_COMPUTE
#define SCENE_CLOUDS_PRECOMPUTED
#endif

#include "/lib/common/biome_tint.glsl"
#include "/lib/atmosphere/sandstorm.glsl"
#include "/lib/lighting/shadows.glsl"
#include "/lib/water/water.glsl"
#include "/lib/outline/outline.glsl"
#include "/lib/atmosphere/atmosphere.glsl"
#include "/lib/atmosphere/godrays.glsl"
#if defined SHAFTS_HALF_RES || defined SHAFTS_FROXELS
#include "/lib/atmosphere/world_shafts.glsl"
#ifdef SHAFTS_TRANSIENT
/*
const int colortex9Format = RGBA16F;
*/
uniform sampler2D colortex9;
#else
uniform sampler2D shaftHistorySampler;
uniform int frameCounter;
#endif
#endif
#include "/lib/water/underwater.glsl"
#include "/lib/post/kit_bloom.glsl"
#include "/lib/post/kit_tonemap.glsl"

#if defined SHAFTS_HALF_RES || defined SHAFTS_FROXELS
vec3 ApplyWorldShafts(vec3 color, ivec2 pixel, ScenePixel sp) {
    float reach = min(sp.distance, SHAFT_REACH);
    if (reach <= 2.0 || sp.direction.y <= -0.65 || ShaftLightShare(SunPathLight()) <= 0.0) {
        return color;
    }
    ivec2 grid = ShaftGrid(textureSize(depthtex0, 0));
    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    vec2 p = uv * vec2(grid) - 0.5;
    ivec2 base = ivec2(floor(p));
    vec2 f = fract(p);
    float inverseTolerance = 1.0 / (0.5 + 0.08 * reach);
    float sum = 0.0;
    float weights = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 side = ivec2(i & 1, i >> 1);
        ivec2 tap = clamp(base + side, ivec2(0), grid - 1);
#ifdef SHAFTS_TRANSIENT
        if (any(greaterThanEqual(tap, textureSize(colortex9, 0)))) {
            continue;
        }
        vec2 shaft = texelFetch(colortex9, tap, 0).rg;
#else
        vec2 shaft = texelFetch(shaftHistorySampler, tap + ShaftHistoryOffset(frameCounter, grid), 0).rg;
#endif
        vec2 w = mix(1.0 - f, f, vec2(side));
        float weight = w.x * w.y * ShaftDepthWeight((shaft.g - reach) * inverseTolerance);
        sum += shaft.r * weight;
        weights += weight;
    }
    if (sum <= 0.0) {
        return color;
    }
#ifdef SHAFTS_HALF_RES
    if (sum >= 0.85 * weights) {
        return color;
    }
    float lit = sum / max(weights, 1.0e-5);
    float beam = ShaftBeam(lit, reach) * min(weights * 4.0, 1.0);
#else
    float beam = sum / max(weights, 0.25);
#endif
    return color + ShaftColor(sp.direction) * beam * (1.0 - clamp(color, 0.0, 1.0));
}
#endif

#if defined HDR && HDR_PRECISION == 0
/*
const int colortex0Format = R11F_G11F_B10F;
*/
#elif defined HDR
/*
const int colortex0Format = RGBA16F;
*/
#endif
#include "/lib/post/kit_grade.glsl"
#include "/lib/common/biome_tint.glsl"
#include "/lib/atmosphere/dust_event.glsl"
#ifdef GAME_FOG
#include "/lib/atmosphere/game_fog.glsl"
#endif

#ifdef ATMOSPHERE_VOLUMETRIC
#ifdef AIR_FROXELS
uniform sampler3D airFroxelSampler;
#include "/lib/atmosphere/air_froxels.glsl"
#else
uniform sampler2D colortex11;

vec4 LowResAtmosphere(ivec2 pixel, float centerDepth) {
    ivec2 screenMax = MaxScreenPixel();
    ivec2 lowMax = ivec2(floor(vec2(viewWidth, viewHeight) * 0.5)) - 1;
    float centerDistance = LinearDepthDistance(centerDepth);
    float tolerance = 0.1 * min(centerDistance, 1.0e4) + 0.5;
    vec2 lowPos = (vec2(pixel) + 0.5) * 0.5 - 0.5;
    ivec2 center = ivec2(floor(lowPos + 0.5));
    vec4 sum = vec4(0.0);
    float weightSum = 0.0;
    vec4 nearest = vec4(0.0, 0.0, 0.0, 1.0);
    float nearestGap = 1.0e30;
    for (int k = 0; k < 9; k++) {
        ivec2 tap = clamp(center + ivec2(k % 3 - 1, k / 3 - 1), ivec2(0), lowMax);
        vec4 air = texelFetch(colortex11, tap, 0);
        float gap = abs(LinearDepthDistance(ReadSurfaceDepth(min(tap * 2, screenMax))) - centerDistance);
        vec2 offset = vec2(tap) - lowPos;
        float weight = exp(-dot(offset, offset) * 0.9) * exp(-gap / tolerance);
        sum += air * weight;
        weightSum += weight;
        if (gap < nearestGap) {
            nearestGap = gap;
            nearest = air;
        }
    }
    return weightSum > 1.0e-4 ? sum / weightSum : nearest;
}
#endif

bool AirApplies() {
    return (IsOverworldSky() || IsNether()) && isEyeInWater != 1 && isEyeInWater != 2;
}

float AirFogShare(ScenePixel sp) {
    if (sp.sky) {
        return 1.0;
    }
    return IsNether() ? VanillaFogAmount(sp.distance) : FogAmountAt(sp.direction * sp.distance);
}

#ifdef AIR_FROXELS
vec3 ApplyVolumetricAir(vec3 color, ivec2 pixel, ScenePixel sp) {
    if (!AirApplies()) {
        return color;
    }
    float surfaceDistance = sp.sky ? AIR_FROXEL_DISTANCE : sp.distance;
    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    float reach = mix(surfaceDistance, AIR_FROXEL_DISTANCE, AirFogShare(sp));
    vec4 air = texture(airFroxelSampler, AirFroxelCoord(uv, reach));
    if (!(air.a > 0.0)) {
        return color;
    }
    return color * air.a + air.rgb;
}

vec4 AirUpTo(ivec2 pixel, float distance) {
    if (!AirApplies()) {
        return vec4(0.0, 0.0, 0.0, 1.0);
    }
    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    return texture(airFroxelSampler, AirFroxelCoord(uv, distance));
}
#else
vec4 sceneAir = vec4(0.0, 0.0, 0.0, 1.0);
float sceneAirReach = 1.0;

vec3 ApplyVolumetricAir(vec3 color, ivec2 pixel, ScenePixel sp) {
    if (!AirApplies()) {
        return color;
    }
    sceneAir = LowResAtmosphere(pixel, sp.depth);
    sceneAirReach = mix(sp.sky ? 160.0 : sp.distance, 160.0, AirFogShare(sp));
    return color * sceneAir.a + sceneAir.rgb;
}

vec4 AirUpTo(ivec2 pixel, float distance) {
    float through = pow(max(sceneAir.a, 1.0e-4), clamp(distance / sceneAirReach, 0.0, 1.0));
    return vec4(sceneAir.rgb * (1.0 - through) / max(1.0 - sceneAir.a, 1.0e-3), through);
}
#endif

vec3 AirDustColor(vec4 air) {
    return air.rgb / max(1.0 - air.a, 1.0e-3);
}
#endif

#ifdef OVERLAY_PASS
/*
const int colortex11Format = RG16F;
const bool colortex11Clear = false;
*/
uniform sampler2D colortex11;
#endif

#if (defined DUST_PUFFS && !defined WEATHER_FX_COMPUTE) || GRADE_MUTE > 0
uniform sampler2D rcLightmap;
#endif
#if GRADE_MUTE > 0
#include "/lib/post/kit_mute.glsl"
#endif

#if defined DUST_PUFFS && !defined WEATHER_FX_COMPUTE
#include "/lib/lighting/forward_light.glsl"
#include "/lib/atmosphere/dust_puffs.glsl"

vec3 DustPuffLight(vec3 playerPos, out float sunShare) {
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

vec3 ApplyDustPuffs(vec3 color, ivec2 pixel, ScenePixel sp, inout float reach) {
    if (!IsOverworldSky() || isEyeInWater != 0 || (sp.depth >= 0.0 && sp.depth < 0.56)) {
        return color;
    }
    float warm = clamp(airClimateWarm, 0.0, 1.0);
    if (warm <= 0.0) {
        return color;
    }
    TraceWind wind = GetTraceWind(frameTimeCounter, rainStrength, thunderStrength);
    float windy = warm * smoothstep(1.0, 2.0, wind.strength);
    float calm = max(DustAmount(), windy) * float(DESERT_DUST_PUFFS) * 0.01
               * smoothstep(0.15, 0.85, float(eyeBrightnessSmooth.y) / 240.0);
    if (calm <= 0.0) {
        return color;
    }
    DustPuff puff;
    puff.t = 1.0e10;
    PuffLayer layer = PuffLayer(wind.drift * float(DESERT_DUST_WIND), min(0.6 * calm, 1.0), wind.clock);
    if (!DustPuffWalk(sp.direction, reach, layer, wind.direction, puff)) {
        return color;
    }
    ScenePixel at = sp;
    at.sky = false;
    at.distance = puff.t;
    at.playerPos = puff.playerPos;
    float sunShare;
    vec3 light = DustPuffLight(puff.playerPos, sunShare);
    float tone = 1.0 + (puff.tone - 1.0) * mix(0.35, 1.0, sunShare);
    vec3 puffColor = ApplyFog(DustPuffAlbedo(puff) * tone * light, at);
#ifdef ATMOSPHERE_VOLUMETRIC
    vec4 air = AirUpTo(pixel, puff.t);
    puffColor = puffColor * air.a + air.rgb;
#endif
    reach = puff.t;
    return mix(color, puffColor, float(DESERT_DUST_OPACITY) * puff.alpha);
}
#endif

#ifdef WEATHER_FX_COMPUTE
#ifdef DUST_PUFFS
#include "/lib/common/wind_source.glsl"
#endif

vec3 ApplyWeatherFx(vec3 color, ivec2 pixel, ScenePixel sp, float reach) {
    if (!IsOverworldSky() || isEyeInWater != 0 || (sp.depth >= 0.0 && sp.depth < 0.56)) {
        return color;
    }
    float skyAccess = smoothstep(0.15, 0.85, float(eyeBrightnessSmooth.y) / 240.0);
    if (skyAccess <= 0.0) {
        return color;
    }
    float puffCalm = 0.0;
#ifdef DUST_PUFFS
    float warm = clamp(airClimateWarm, 0.0, 1.0);
    if (warm > 0.0) {
        TraceWind wind = GetTraceWind(frameTimeCounter, rainStrength, thunderStrength);
        float windy = warm * smoothstep(1.0, 2.0, wind.strength);
        puffCalm = max(DustAmount(), windy) * float(DESERT_DUST_PUFFS) * 0.01 * skyAccess;
    }
#endif
    float storm = StormAmount();
    float blizzard = BlizzardAmount();
    if (puffCalm <= 0.0 && storm <= 0.0 && blizzard <= 0.0) {
        return color;
    }
    ivec2 halfSize = max(ivec2(floor(vec2(viewWidth, viewHeight) * 0.5)), ivec2(1));
    ivec2 cell = min(pixel >> 1, halfSize - 1);
    vec4 fx = texelFetch(colortex14, cell + ivec2(halfSize.x, 0), 0);
    if (fx.a > 0.0) {
        color = mix(color, fx.rgb * 2.0, fx.a);
    }
#ifdef STORM_PASS
    if (storm > 0.0) {
        vec2 grain = texelFetch(colortex11, pixel, 0).rg;
        if (grain.x > 0.0 && grain.y >= 0.0 && grain.x < reach) {
            float day = smoothstep(-0.18, 0.16, SunElevation());
            vec3 sand = StormOchre() * mix(0.25, 1.0, day);
            float tone = grain.y >= 1.0 ? 1.25 : 1.1;
            vec3 grainColor = sand * 1.15 * tone;
#ifdef ATMOSPHERE_VOLUMETRIC
            vec4 air = AirUpTo(pixel, grain.x);
            grainColor = mix(grainColor, AirDustColor(air) * tone * air.a + air.rgb, smoothstep(0.0, 0.05, 1.0 - air.a));
#endif
            color = mix(color, grainColor, fract(grain.y) * skyAccess);
        }
    }
#endif
    return color;
}
#endif

#ifdef ATMOSPHERE_MORNING_MIST
#include "/lib/atmosphere/morning_mist.glsl"
#endif
#if NIGHT_MIST > 0
#include "/lib/atmosphere/night_mist.glsl"
#endif

#if (defined WEATHER_SANDSTORM || defined WEATHER_BLIZZARD) && !defined WEATHER_FX_COMPUTE
#define WIND_EFFECTS
#include "/lib/atmosphere/wind.glsl"
#if !defined STORM_PASS && defined WEATHER_SANDSTORM
#include "/lib/atmosphere/sand_grains.glsl"
#endif

vec3 ApplyStormStreaks(vec3 color, ivec2 pixel, ScenePixel sp, float reach) {
    float storm = StormAmount();
    float blizzard = BlizzardAmount();
    if (!IsOverworldSky() || isEyeInWater != 0 || (storm <= 0.0 && blizzard <= 0.0)) {
        return color;
    }
    if (sp.depth >= 0.0 && sp.depth < 0.56) {
        return color;
    }
    float skyAccess = smoothstep(0.15, 0.85, float(eyeBrightnessSmooth.y) / 240.0);
    if (skyAccess <= 0.0) {
        return color;
    }
    vec3 dir = sp.direction;
    float surfaceDistance = reach;
    float day = smoothstep(-0.18, 0.16, SunElevation());
#ifdef WEATHER_SANDSTORM
    if (storm > 0.0) {
        vec3 sand = StormOchre() * mix(0.25, 1.0, day);
        color = mix(color, sand * 0.9, WindSandStreaks(dir, surfaceDistance, storm) * skyAccess * 0.7);
#ifdef STORM_PASS
        vec2 grain = texelFetch(colortex11, pixel, 0).rg;
#else
        vec2 grain = vec2(0.0);
        SandGrain found;
        if (SandGrains(dir, surfaceDistance, storm, found)) {
            grain = vec2(found.t, (found.tone > 1.2 ? 1.0 : 0.0) + min(found.alpha, 0.999));
        }
#endif
        if (grain.x <= 0.0 || grain.y < 0.0 || grain.x >= surfaceDistance) {
            return color;
        }
        float tone = grain.y >= 1.0 ? 1.25 : 1.1;
        vec3 grainColor = sand * 1.15 * tone;
#ifdef ATMOSPHERE_VOLUMETRIC
        vec4 air = AirUpTo(pixel, grain.x);
        grainColor = mix(grainColor, AirDustColor(air) * tone * air.a + air.rgb, smoothstep(0.0, 0.05, 1.0 - air.a));
#endif
        return mix(color, grainColor, fract(grain.y) * skyAccess);
    }
#endif
#ifdef WEATHER_BLIZZARD
    if (blizzard > 0.0) {
        vec3 snow = mix(vec3(0.42, 0.48, 0.60), vec3(0.90, 0.94, 1.00), day);
        color = mix(color, snow, WindSandStreaks(dir, surfaceDistance, blizzard) * skyAccess * 0.6);
        color = mix(color, snow * 1.08, StormGrains(dir, surfaceDistance, blizzard) * skyAccess);
    }
#endif
    return color;
}
#endif

#ifdef FLOOD_ACTIVE
uniform sampler3D rcFloodSampler;
#endif
#if defined ATMOSPHERE_CAVE_DUST && !defined RC && defined RC_HANDHELD_LIGHT
#include "/lib/rc/rc_held_light.glsl"
#endif

#if defined BIOME_MOTES || defined ATMOSPHERE_CAVE_DUST
#define MOTES_PASS
#ifdef MOTES_COMPUTE
#include "/lib/atmosphere/motes_gate.glsl"
#else
#include "/lib/atmosphere/motes.glsl"
#endif

#ifdef ATMOSPHERE_CAVE_DUST
vec3 CaveDustLight(vec3 worldPos) {
#ifdef FLOOD_ACTIVE
    vec3 light = texture(rcFloodSampler, fract(worldPos / 128.0)).rgb;
#else
    float reach = length(worldPos - cameraPosition);
    vec3 light = vec3(1.0, 0.85, 0.65) * (float(eyeBrightnessSmooth.x) / 240.0) * exp2(reach * log2(0.85));
#endif
#if !defined RC && defined RC_HANDHELD_LIGHT
    vec3 handColor;
    float handLevel = RcHeldLight(handColor);
    if (handLevel > 0.0) {
        float handReach = distance(worldPos - cameraPosition, RcHeldLightPlayer());
        vec3 hand = handColor * (handLevel / 15.0) * exp2(handReach * log2(0.85));
        if (max(hand.r, max(hand.g, hand.b)) > max(light.r, max(light.g, light.b))) {
            light = hand;
        }
    }
#endif
    return light;
}
#endif

#ifdef MOTES_COMPUTE
vec3 ApplyMotes(vec3 color, ivec2 pixel, ScenePixel sp) {
    if (isEyeInWater != 0 || (sp.depth >= 0.0 && sp.depth < 0.56)) {
        return color;
    }
    int mask = MotesActiveMask();
    if (mask == 0) {
        return color;
    }
    vec2 m = texelFetch(colortex11, pixel, 0).rg;
    float surfaceDistance = sp.sky ? 1.0e4 : sp.distance;
    if (m.x <= 0.0 || m.y >= 0.0 || m.x >= surfaceDistance) {
        return color;
    }
    float code = -m.y - 1.0;
    int packedKind = int(floor(code * 0.5));
    float tone = clamp(code - float(packedKind) * 2.0, 0.0, 1.0);
    vec3 dir = sp.direction;
#ifdef BIOME_MOTES
    if (packedKind == 0) {
        return mix(color, mix(vec3(0.45, 0.28, 0.75), vec3(0.88, 0.74, 1.00), tone), 0.85);
    }
    float day = smoothstep(-0.10, 0.20, SunElevation());
    float skyAccess = SkyWeatherShown();
    if (packedKind == 1) {
        float flower = clamp(airBiomeFlower, 0.0, 1.0);
        float cherry = clamp(airBiomeCherry, 0.0, 1.0);
        float meadow = min(flower + cherry, 1.0) * day * (1.0 - rainStrength) * skyAccess;
        float glint = pow(max(dot(dir, SunPathSun()), 0.0), 3.0);
        vec3 pollen = mix(vec3(0.80, 0.62, 0.20), vec3(1.00, 0.92, 0.55), tone) * (0.80 + 0.25 * glint);
        return mix(color, pollen, meadow * (1.0 - 0.6 * cherry / max(flower + cherry, 1.0e-3)));
    }
    if (packedKind == 2 || packedKind == 5) {
        float petals = clamp(airBiomeCherry, 0.0, 1.0) * day * (1.0 - rainStrength) * skyAccess;
        float glint = pow(max(dot(dir, SunPathSun()), 0.0), 3.0);
        vec3 petal = mix(vec3(0.78, 0.42, 0.56), vec3(1.00, 0.84, 0.90), tone);
        float varScale = packedKind == 5 ? 0.94 : 0.98;
        return mix(color, petal * varScale * (0.85 + 0.2 * glint), petals);
    }
    if (packedKind == 3) {
        float fireflies = clamp(airBiomeSwamp, 0.0, 1.0) * (1.0 - day) * (1.0 - rainStrength);
#if STYLE == 2
        vec3 glow = vec3(0.55, 0.95, 1.00) * (tone > 0.9 ? 1.6 : (tone > 0.6 ? 1.0 : 0.45));
#else
        vec3 glow = vec3(0.80, 1.00, 0.40) * (tone > 0.9 ? 1.6 : (tone > 0.6 ? 1.0 : 0.45));
#endif
        return mix(color, glow, (0.35 + 0.65 * tone) * fireflies);
    }
#endif
#ifdef ATMOSPHERE_CAVE_DUST
    if (packedKind == 4) {
        float cave = 1.0 - smoothstep(0.15, 0.6, float(eyeBrightnessSmooth.y) / 240.0);
        vec3 worldPos = gbufferModelViewInverse[3].xyz + cameraPosition + dir * m.x;
        vec3 flood = CaveDustLight(worldPos);
        float lit = smoothstep(0.03, 0.15, max(flood.r, max(flood.g, flood.b)));
        float fade = 1.0 - smoothstep(22.0 * 0.6, 22.0, m.x);
        return mix(color, flood * (1.2 + tone), lit * cave * 0.8 * fade);
    }
#endif
    return color;
}
#else
vec3 ApplyMotes(vec3 color, ivec2 pixel, ScenePixel sp) {
    if (isEyeInWater != 0 || (sp.depth >= 0.0 && sp.depth < 0.56)) {
        return color;
    }
    float surfaceDistance = sp.sky ? 1.0e4 : sp.distance;
    vec3 dir = sp.direction;
    Mote mote;
#ifdef BIOME_MOTES
    if (IsEnd()) {
#ifdef FX_END_DUST
        return color;
#endif
        MoteLook look = MoteLook(4.0, 0.22, vec3(0.0, 0.3 * frameTimeCounter, 0.0), -7.0, 9.0, MOTE_END, 0.5, 0.5,
                                 0.25, 0.0);
        if (Motes(dir, surfaceDistance, look, mote) > 0.0) {
            color = mix(color, mix(vec3(0.45, 0.28, 0.75), vec3(0.88, 0.74, 1.00), mote.tone), 0.85);
        }
        return color;
    }
#endif
    if (!IsOverworldSky()) {
        return color;
    }
    float day = smoothstep(-0.10, 0.20, SunElevation());
    float skyAccess = SkyWeatherShown();
#ifdef BIOME_MOTES
    float flower = clamp(airBiomeFlower, 0.0, 1.0);
    float cherry = clamp(airBiomeCherry, 0.0, 1.0);
    float meadow = min(flower + cherry, 1.0) * day * (1.0 - rainStrength) * skyAccess;
    if (meadow > 0.02) {
        float glint = pow(max(dot(dir, SunPathSun()), 0.0), 3.0);
#if defined RC || GROUND_MAP_ACTIVE == 1
        MoteLook pollenLook = MoteLook(1.5, 0.32 * float(POLLEN_DENSITY), vec3(0.0), 0.0, 0.0, MOTE_POLLEN, 0.45,
                                       0.35, 0.40, 5.0);
        if (float(POLLEN_DENSITY) > 0.0 && Motes(dir, surfaceDistance, pollenLook, mote) > 0.0) {
            vec3 pollen = mix(vec3(0.80, 0.62, 0.20), vec3(1.00, 0.92, 0.55), mote.tone) * (0.80 + 0.25 * glint);
            color = mix(color, pollen, meadow * (1.0 - 0.6 * cherry / max(flower + cherry, 1.0e-3)));
        }
#endif
        float petals = cherry * day * (1.0 - rainStrength) * skyAccess;
        if (petals > 0.02) {
            vec3 fall = vec3(WIND_DIRECTION.x * 0.15, -0.30, WIND_DIRECTION.y * 0.15) * frameTimeCounter;
            MoteLook petalLook = MoteLook(2.0, 0.20, fall, -2.0, 3.0, MOTE_PETAL, 0.6, 0.3, 1.5, 0.0);
            if (Motes(dir, surfaceDistance, petalLook, mote) > 0.0) {
                vec3 petal = mix(vec3(0.78, 0.42, 0.56), vec3(1.00, 0.84, 0.90), mote.tone);
                color = mix(color, petal * mix(1.0, 0.92, mote.variation) * (0.85 + 0.2 * glint), petals);
            }
        }
    }
    float fireflies = clamp(airBiomeSwamp, 0.0, 1.0) * (1.0 - day) * (1.0 - rainStrength);
    if (fireflies > 0.02) {
        MoteLook look = MoteLook(3.0, 0.14, vec3(0.0), -1.5, 3.0, MOTE_FIREFLY, 0.45, 0.25, 0.35, 0.0);
        if (Motes(dir, surfaceDistance, look, mote) > 0.0) {
#if STYLE == 2
            vec3 glow = vec3(0.55, 0.95, 1.00) * (mote.tone > 0.9 ? 1.6 : (mote.tone > 0.6 ? 1.0 : 0.45));
#else
            vec3 glow = vec3(0.80, 1.00, 0.40) * (mote.tone > 0.9 ? 1.6 : (mote.tone > 0.6 ? 1.0 : 0.45));
#endif
            color = mix(color, glow, (0.35 + 0.65 * mote.tone) * fireflies);
        }
    }
#endif
#ifdef ATMOSPHERE_CAVE_DUST
    float cave = 1.0 - smoothstep(0.15, 0.6, float(eyeBrightnessSmooth.y) / 240.0);
    if (cave > 0.02) {
        vec3 drift = vec3(0.05, 0.02, 0.03) * frameTimeCounter;
        MoteLook look = MoteLook(2.0, 0.25 * float(CAVE_DUST_AMOUNT), drift, -3.0, 4.0, MOTE_CAVE, 0.4, 0.3, 0.5, 0.0);
        if (Motes(dir, surfaceDistance, look, mote) > 0.0) {
            vec3 flood = CaveDustLight(mote.worldPos);
            float lit = smoothstep(0.03, 0.15, max(flood.r, max(flood.g, flood.b)));
            float fade = 1.0 - smoothstep(MOTE_REACH * 0.6, MOTE_REACH, distance(mote.worldPos, cameraPosition));
            color = mix(color, flood * (1.2 + mote.tone), lit * cave * 0.8 * fade);
        }
    }
#endif
    return color;
}
#endif
#endif


#ifdef FLOOD_ACTIVE
vec3 SceneColorAt(ivec2 pixel, ScenePixel sp) {
    vec3 color = texelFetch(colortex0, pixel, 0).rgb;
    if (sp.sky) {
        return color;
    }
    vec3 worldPos = sp.playerPos + cameraPosition;
    ivec3 offset = abs(ivec3(floor(worldPos)) - ivec3(floor(cameraPosition)));
    float reach = min(float(shadowDistance) * VOXEL_REACH_MUL, 64.0) - 4.0;
    if (float(max(offset.x, max(offset.y, offset.z))) >= reach) {
        return color;
    }
    vec3 flood = texture(rcFloodSampler, fract(worldPos / 128.0)).rgb;
    float heat = smoothstep(0.20, 0.50, flood.r);
    if (IsNether()) {
        heat *= step(flood.g, flood.r * 0.70) * step(flood.b, flood.r * 0.40);
    } else {
        heat *= step(flood.r * 0.25, flood.g) * step(flood.g, flood.r * 0.52) * step(flood.b, flood.r * 0.18);
    }
    if (heat <= 0.0) {
        return color;
    }
    float wave = sin(dot(worldPos.xz, vec2(1.7, 1.1)) * 2.0 + worldPos.y * 3.0 + frameTimeCounter * 5.000368);
    int shift = wave > 0.35 ? 1 : (wave < -0.35 ? -1 : 0);
    return texelFetch(colortex0, ClampScreenPixel(pixel + ivec2(0, shift)), 0).rgb;
}
#else
vec3 SceneColorAt(ivec2 pixel, ScenePixel sp) {
    return texelFetch(colortex0, pixel, 0).rgb;
}
#endif

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    ScenePixel sp = ReadScenePixel(pixel);
    vec3 sceneColor = SceneColorAt(pixel, sp);

#ifdef HDR
    vec3 color = sceneColor;
#else
    vec3 color = sceneColor + texelFetch(colortex14, pixel, 0).rgb;
#endif
    color = ApplyGodrays(color, pixel, sp);
    color = ApplyFog(color, sp);
    color = ApplyNetherSky(color, sp);
#ifdef BLOOM
    vec2 kitUv = (vec2(pixel) + vec2(0.5)) / vec2(viewWidth, viewHeight);
    vec3 kitBloom = kitSampleBloom(colortex1, kitUv);
    if (sp.sky) {
        color += kitBloom;
    }
#endif
    color = ApplyClouds(color, pixel, sp);
#ifdef ATMOSPHERE_VOLUMETRIC
    color = ApplyVolumetricAir(color, pixel, sp);
#endif
#if defined SHAFTS_HALF_RES || defined SHAFTS_FROXELS
    color = ApplyWorldShafts(color, pixel, sp);
#endif
    float reach = sp.sky ? 1.0e4 : sp.distance;
#if defined DUST_PUFFS && !defined WEATHER_FX_COMPUTE
    color = ApplyDustPuffs(color, pixel, sp, reach);
#endif
#ifdef ATMOSPHERE_MORNING_MIST
    color = ApplyMorningMist(color, sp, reach);
#endif
#if NIGHT_MIST > 0
    color = ApplyNightMist(color, sp, reach);
#endif
#ifdef MOTES_PASS
    color = ApplyMotes(color, pixel, sp);
#endif
#ifdef WEATHER_FX_COMPUTE
    color = ApplyWeatherFx(color, pixel, sp, reach);
#elif defined WIND_EFFECTS
    color = ApplyStormStreaks(color, pixel, sp, reach);
#endif
    color = ApplyUnderwater(color, pixel, sp);
    color = ApplyInLava(color, pixel, sp);

#ifdef BLOOM
    if (!sp.sky) {
        color += kitBloom;
    }
#endif
#ifdef GAME_FOG
    color = ApplyGameFog(color, sp);
#endif

    color = ApplyColorGrade(color);
#if GRADE_MUTE > 0
    color = ApplyMute(color, pixel, sp);
#endif
    color = kitApplyTonemap(color);
#ifdef CINEMATIC_LIGHT
    color = kitApplyCinematicCurve(color);
#endif

    color = kitApplySceneGrade(color);
    color = kitApplyFinalGrade(color);

#ifdef HDR
    color = clamp(color, 0.0, 1.0);
#endif
    sceneOutput = vec4(color, 1.0);
}
