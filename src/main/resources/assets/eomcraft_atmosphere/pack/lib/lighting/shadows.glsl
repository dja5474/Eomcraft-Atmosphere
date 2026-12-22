#ifndef SHADOWS_GLSL
#define SHADOWS_GLSL

#include "/lib/common/sun_path.glsl"

#if SHADOW_PIXEL > 0 && !defined SHADOW_COLORED
#define SHADOW_SIMPLE
#else
const float SHADOW_DISTORT_BIAS = clamp(1.0 - 20.0 / max(shadowDistance, 24.0), 0.45, 0.85);
#endif

vec3 ShadowDistortion(vec3 shadowClipPos) {
#ifdef SHADOW_SIMPLE
    shadowClipPos.xy /= 0.8 * abs(shadowClipPos.xy) + 0.2;
#else
    shadowClipPos.xy /= length(shadowClipPos.xy) * SHADOW_DISTORT_BIAS + (1.0 - SHADOW_DISTORT_BIAS);
#endif
    shadowClipPos.z *= 0.2;
    return shadowClipPos;
}

#ifdef SHADOWS

#include "/lib/lighting/natural_light.glsl"

/*
const int shadowcolor0Format = RGBA8;
const bool shadowcolor0Clear = true;
const vec4 shadowcolor0ClearColor = vec4(1.0, 1.0, 1.0, 1.0);
*/

uniform sampler2D shadowtex1;
#ifdef SHADOW_COLORED
uniform sampler2D shadowtex0;
uniform sampler2D shadowcolor0;
#endif
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
#ifndef CAMERA_POSITION_UNIFORM
#define CAMERA_POSITION_UNIFORM
uniform vec3 cameraPosition;
#endif
uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform vec3 upPosition;

vec3 SunPathShadowView(vec3 irisView) {
#if SUN_SEASONS > 0
    mat3 rotation = mat3(shadowModelView);
    return rotation * SunPathToIris(irisView * rotation);
#else
    return irisView;
#endif
}

float ShadowDepthCompare(sampler2D shadowTex, vec2 uv, float biasedZ, float invSoftDepth) {
    float stored = textureLod(shadowTex, uv, 0.0).x;
    return 1.0 - clamp((biasedZ - stored) * invSoftDepth, 0.0, 1.0);
}

vec3 ShadowClip(vec3 playerPos) {
    vec3 view = (shadowModelView * vec4(playerPos, 1.0)).xyz;
    return (shadowProjection * vec4(SunPathShadowView(view), 1.0)).xyz;
}

float ShadowAirVisibility(vec3 clip) {
    vec3 uv = ShadowDistortion(clip) * 0.5 + 0.5;
    if (any(lessThanEqual(uv, vec3(0.0))) || any(greaterThanEqual(uv, vec3(1.0)))) {
        return 1.0;
    }
    return ShadowDepthCompare(shadowtex1, uv.xy, uv.z, 15.0 / max(abs(shadowProjection[2].z), 1.0e-6));
}

#if !defined SHADOW_SMOOTH_LOOKUP && SHADOW_PIXEL == 0
float ShadowSamplePcf(sampler2D shadowTex, vec2 uv, float biasedZ, float invSoftDepth, float radius) {
    float lit = ShadowDepthCompare(shadowTex, uv + vec2(radius, 0.35 * radius), biasedZ, invSoftDepth);
    lit += ShadowDepthCompare(shadowTex, uv + vec2(-radius, -0.35 * radius), biasedZ, invSoftDepth);
    lit += ShadowDepthCompare(shadowTex, uv + vec2(-0.35 * radius, radius), biasedZ, invSoftDepth);
    lit += ShadowDepthCompare(shadowTex, uv + vec2(0.35 * radius, -radius), biasedZ, invSoftDepth);
    return lit * 0.25;
}
#endif

vec3 SunShadowTransmission(vec3 playerPos, vec3 normal) {
    float range = max(shadowDistance, 1.0);
    float distSq = dot(playerPos, playerPos);
    if (distSq >= range * range) {
        return vec3(1.0);
    }

#ifdef SHADOW_SIMPLE
#ifdef SHADOW_SMOOTH_LOOKUP
    vec3 rel = playerPos + normal * 0.15;
#else
    vec3 camFract = fract(cameraPosition);
    vec3 cell = floor((playerPos + camFract) * float(SHADOW_PIXEL) + normal * 0.5);
    vec3 rel = (cell + 0.5) / float(SHADOW_PIXEL) - camFract;
#endif
    vec3 uv = ShadowDistortion(ShadowClip(rel)) * 0.5 + 0.5;
    if (any(lessThanEqual(uv, vec3(0.0))) || any(greaterThanEqual(uv, vec3(1.0)))) {
        return vec3(1.0);
    }
    float zPerBlock = max(0.1 * abs(shadowProjection[2].z), 1.0e-6);
    float bias = 0.06;
    float slope = 1.5;
#if defined ENTITY_SHADOWS_PLAYER && !defined SHADOW_SMOOTH_LOOKUP
    float contact = 1.0 - smoothstep(9.0, 64.0, distSq);
    bias = mix(bias, 0.04, contact);
    slope = mix(slope, 4.0, contact);
#endif
    float lit = ShadowDepthCompare(shadowtex1, uv.xy, uv.z - bias * zPerBlock, slope / zPerBlock);
    return vec3(mix(lit, 1.0, distSq / (range * range)));
#else
    float dist = sqrt(distSq);
    float distortApprox = (dist / range) * SHADOW_DISTORT_BIAS + (1.0 - SHADOW_DISTORT_BIAS);
    float texelWorld = (2.0 * range / float(shadowMapResolution))
                     * (distortApprox * distortApprox / (1.0 - SHADOW_DISTORT_BIAS));

    float normalLen = length(normal);
    bool isSurface = normalLen > 0.25;
    vec3 rel = playerPos;
    float snapPush = 0.0;
    if (isSurface) {
        vec3 n = normal / normalLen;
#ifdef SHADOW_SMOOTH_LOOKUP
        rel += n * clamp(texelWorld * 1.15, 0.14, 0.45);
#elif SHADOW_PIXEL > 0
        vec3 camFract = fract(cameraPosition);
        rel = (floor((playerPos + camFract) * float(SHADOW_PIXEL) + n * 0.5) + 0.5) / float(SHADOW_PIXEL) - camFract;
        snapPush = 0.5 / float(SHADOW_PIXEL);
        float extraPush = max(clamp(texelWorld * 0.85, 0.03, 0.42) - snapPush, 0.0);
        rel += n * extraPush;
#else
        rel += n * clamp(texelWorld * 0.85, 0.03, 0.42);
#endif
    }

    vec3 rawClip = ShadowClip(rel);
    vec3 shadowUV = ShadowDistortion(rawClip) * 0.5 + 0.5;
    if (shadowUV.z < 1.0
        && shadowUV.x > 0.0 && shadowUV.x < 1.0
        && shadowUV.y > 0.0 && shadowUV.y < 1.0) {
        float radialFade = 1.0 - smoothstep(range * 0.80, range, dist);
        float frustumEdge = max(abs(rawClip.x), abs(rawClip.y));
        float edgeFade = radialFade * (1.0 - smoothstep(0.92, 1.0, frustumEdge));
        if (edgeFade <= 0.0) {
            return vec3(1.0);
        }

        float zPerBlock = 0.1 * abs(shadowProjection[2].z);
#ifdef SHADOW_SMOOTH_LOOKUP
        float zBiasBlocks = 0.18 + 0.35 * min(texelWorld, 0.50);
#else
        float zBiasBlocks = 0.06 + 0.35 * min(texelWorld, 0.50) + snapPush;
#endif
        float biasedZ = max(shadowUV.z - zPerBlock * zBiasBlocks, 0.0);
        float invSoftDepth = 1.0 / max(zPerBlock * 0.35, 1.0e-6);

#if !defined SHADOW_SMOOTH_LOOKUP && SHADOW_PIXEL == 0
        float pcfRadius = 1.0 / float(shadowMapResolution);
        float lit1 = ShadowSamplePcf(shadowtex1, shadowUV.xy, biasedZ, invSoftDepth, pcfRadius);
#else
        float lit1 = ShadowDepthCompare(shadowtex1, shadowUV.xy, biasedZ, invSoftDepth);
#endif
        vec3 transmitted = vec3(lit1);
#ifdef SHADOW_COLORED
#if !defined SHADOW_SMOOTH_LOOKUP && SHADOW_PIXEL == 0
        float lit0 = ShadowSamplePcf(shadowtex0, shadowUV.xy, biasedZ, invSoftDepth, pcfRadius);
#else
        float lit0 = ShadowDepthCompare(shadowtex0, shadowUV.xy, biasedZ, invSoftDepth);
#endif
        if (lit1 > lit0 + 1.0e-3) {
            vec3 glass = textureLod(shadowcolor0, shadowUV.xy, 0.0).rgb;
            transmitted = mix(glass * lit1, vec3(lit1), lit0 / max(lit1, 1.0e-4));
        }
#endif
        return mix(vec3(1.0), transmitted, edgeFade);
    }
    return vec3(1.0);
#endif
}

float SunShadowReach(float skyLight, float skyShare, float shadowNL) {
    if (shadowNL <= 0.0) {
        return 0.0;
    }
    return NaturalSunReach(skyLight, skyShare);
}

vec3 SunSurfaceVisibility(vec3 playerPos, vec3 normal, float reach, float facing, bool isPlant, bool isLeaf) {
    if (reach <= 0.0 || (facing <= 0.0 && !isLeaf)) {
        return vec3(1.0);
    }
    vec3 sampleNormal = isPlant ? vec3(0.0, 1.0, 0.0)
                      : (isLeaf ? normalize(mix(normal, SunPathLight(), 0.55)) : normal);
    vec3 shadowTrans = SunShadowTransmission(playerPos, sampleNormal);
#ifdef FOLIAGE_SSS
    if (isLeaf) {
        shadowTrans = mix(shadowTrans, vec3(1.0), 0.18);
    }
#endif
    return shadowTrans;
}

vec3 SunSurfaceFactor(vec3 playerPos, vec3 normal, float reach, float facing,
                      bool isPlant, bool isLeaf, out vec3 sunVis) {
    sunVis = SunSurfaceVisibility(playerPos, normal, reach, facing, isPlant, isLeaf);
    return NaturalSunCombine(reach, vec3(facing) * sunVis);
}

vec3 SunShadowFactor(vec3 playerPos, vec3 normal, float skyLight, float skyShare, float shadowNL) {
    float reach = NaturalSunReach(skyLight, skyShare);
    if (reach <= 0.0) {
        return vec3(1.0);
    }
    float facing = clamp(shadowNL, 0.0, 1.0);
    vec3 sun = vec3(facing);
    if (facing > 0.0) {
        sun *= SunShadowTransmission(playerPos, normal);
    }
    return NaturalSunCombine(reach, sun);
}

float SunDirectShare(vec3 sunFactor, float skyLight, float skyShare, float shadowNL) {
    float lost = 1.0 - dot(sunFactor, NATURAL_LUMA);
    float reach = SunShadowReach(skyLight, skyShare, shadowNL);
    return clamp((reach - lost) / max(float(SHADOW_DARKNESS), 0.05), 0.0, 1.0);
}

#ifdef HDR
vec3 SunHdrFactorReach(vec3 sunFactor, float reach) {
    float gain = (float(HDR_SUN) - 1.0) * (sunAngle <= 0.5 ? 1.0 : 0.0);
    if (gain == 0.0 || reach <= 0.0) {
        return sunFactor;
    }
    vec3 shaded = NaturalSunShaded(reach);
    return sunFactor + max(sunFactor - shaded, 0.0) * gain;
}

vec3 SunHdrFactor(vec3 sunFactor, float skyLight, float skyShare, float shadowNL) {
    return SunHdrFactorReach(sunFactor, NaturalSunReach(skyLight, skyShare));
}

float SunHdrLitShare(vec3 sunLight, float skyLight, float skyShare, float shadowNL) {
    vec3 lit = NaturalSunCombine(NaturalSunReach(skyLight, skyShare), vec3(1.0));
    lit = SunHdrFactor(lit, skyLight, skyShare, shadowNL);
    return clamp(dot(sunLight, NATURAL_LUMA) / max(dot(lit, NATURAL_LUMA), 1.0e-4), 0.0, 1.0);
}
#endif

#endif

#endif
