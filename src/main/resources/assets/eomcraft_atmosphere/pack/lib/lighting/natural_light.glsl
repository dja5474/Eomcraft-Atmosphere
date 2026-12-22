#ifndef NATURAL_LIGHT_GLSL
#define NATURAL_LIGHT_GLSL

const vec3 NATURAL_LUMA = vec3(0.2126, 0.7152, 0.0722);

float SurfaceDirectionalShade(vec3 normal, float skyLight, bool isPlant) {
    if (isPlant) {
        return 0.972;
    }
    float up = clamp(normal.y * 0.5 + 0.5, 0.0, 1.0);
    float hemi = mix(0.56, 1.00, up);
    float wall = 1.0 - 0.08 * abs(normal.x) * (1.0 - abs(normal.y));
    float bounce = 0.06 * smoothstep(0.35, 0.90, skyLight) * (1.0 - abs(normal.y));
    return pow(clamp(hemi * wall + bounce, 0.35, 1.15), 1.0 / 2.2);
}

#ifndef VOXY_PATCH

#include "/lib/common/overworld.glsl"
#include "/lib/common/sun_path.glsl"

#ifndef RAIN_STRENGTH_UNIFORM
#define RAIN_STRENGTH_UNIFORM
uniform float rainStrength;
#endif
uniform float screenBrightness;
uniform float nightVision;
uniform float darknessFactor;
uniform vec3 naturalSunTint;
uniform vec3 naturalSkyTint;
#if defined TRACE_END
const float naturalSunStrength = 0.0;
const vec3 END_CAVE_COLOR = vec3(0.96, 0.88, 1.12);
const vec3 naturalCaveTint = END_CAVE_COLOR / dot(END_CAVE_COLOR, NATURAL_LUMA);
#else
uniform float naturalSunStrength;
uniform vec3 naturalCaveTint;
uniform vec3 foliageSssTint;
#endif

vec3 NaturalNormalizeLuma(vec3 tint) {
    return tint / max(dot(tint, NATURAL_LUMA), 1.0e-4);
}

float NaturalSunReach(float skyLight, float skyShare) {
    float strength = naturalSunStrength * skyShare;
#ifdef SANDSTORM_GLSL
    strength *= 1.0 - 0.6 * StormAmount();
#endif
    return clamp(float(SHADOW_DARKNESS), 0.0, 0.95) * smoothstep(0.50, 0.90, skyLight) * strength;
}

float NaturalSunFacing(vec3 normal, bool isPlant, bool isLeaf) {
    if (isPlant) {
        return 0.80;
    }
    float ndotl = dot(normal, SunPathLight());
#ifdef FOLIAGE_SSS
    if (isLeaf) {
        return clamp(ndotl * 0.65 + 0.48, 0.0, 1.0);
    }
#endif
    return smoothstep(-0.06, 0.38, ndotl);
}

float NaturalEntityFacing(vec3 normal) {
    return clamp(dot(normal, SunPathLight()) * 0.55 + 0.45, 0.0, 1.0);
}

vec3 NaturalSunTint() {
    return naturalSunTint;
}

vec3 NaturalSkyTint() {
    return naturalSkyTint;
}

float NaturalSplit(float reach) {
    float base = clamp(reach / max(float(SHADOW_DARKNESS), 0.05), 0.0, 1.0);
#if defined NATURAL_LIGHT && defined CINEMATIC_LIGHT
    return base * clamp(0.65 + 0.45 * float(CINEMATIC_STRENGTH), 0.0, 1.35);
#elif defined NATURAL_LIGHT
    return base * 0.65;
#elif defined CINEMATIC_LIGHT
    return base * smoothstep(0.0, 0.15, SunPathSun().y) * clamp(float(CINEMATIC_STRENGTH), 0.0, 1.5);
#else
    return 0.0;
#endif
}

vec3 NaturalSunShaded(float reach) {
    if (reach <= 0.0) {
        return vec3(1.0);
    }
    float split = NaturalSplit(reach);
    if (split <= 0.0) {
        return vec3(1.0 - reach);
    }
    vec3 skyTint = mix(vec3(1.0), NaturalSkyTint(), min(split * 0.72, 1.0));
    return skyTint * (1.0 - reach);
}

void NaturalSunTerms(float reach, out vec3 sky, out vec3 sun) {
    float split = NaturalSplit(reach);
    sky = mix(vec3(1.0), NaturalSkyTint(), min(split * 0.72, 1.0)) * (1.0 - reach);
    sun = mix(vec3(1.0), NaturalSunTint(), min(split * 1.05, 1.25)) * reach;
}

vec3 NaturalSunCombine(float reach, vec3 directSun) {
    if (reach <= 0.0) {
        return vec3(1.0);
    }
    vec3 sky, sun;
    NaturalSunTerms(reach, sky, sun);
    return sky + sun * directSun;
}

vec3 NaturalSurfaceSun(float reach, float facing, out vec3 sunVis) {
    sunVis = vec3(1.0);
    if (reach <= 0.0) {
        return vec3(1.0);
    }
    return NaturalSunCombine(reach, vec3(facing));
}

vec3 NaturalCaveFloor(vec3 total, float skyLevel, float blockCoord) {
    float boost = float(CAVE_BRIGHTNESS);
    if (boost <= 0.0) {
        return total;
    }
    float blockShare = clamp((blockCoord - 0.5 / 16.0) * (16.0 / 15.0), 0.0, 1.0);
    float luma = dot(total, NATURAL_LUMA);
    float level = max(luma, blockShare * 0.85);
    float darkMask = (1.0 - smoothstep(0.0, 0.34, level))
                   * (1.0 - 0.55 * smoothstep(0.20, 0.90, skyLevel));
    float effectFade = (1.0 - clamp(darknessFactor, 0.0, 1.0)) * (1.0 - 0.85 * clamp(nightVision, 0.0, 1.0));
#if NIGHT_DARKNESS > 0
    effectFade *= 1.0 - 0.006 * float(NIGHT_DARKNESS);
#endif
    float floorAmp = mix(0.055, 0.115, clamp(screenBrightness, 0.0, 1.0)) * boost * darkMask * effectFade;
    if (floorAmp <= 0.0) {
        return total;
    }
    return total + naturalCaveTint * floorAmp;
}

vec3 ApplyNightPurkinje(vec3 litColor, vec3 totalLight, float blockCoord) {
#ifdef NATURAL_LIGHT
    if (!IsOverworldSky()) {
        return litColor;
    }
    float blockShare = clamp((blockCoord - 0.5 / 16.0) * (16.0 / 15.0), 0.0, 1.0);
    float torchFree = 1.0 - smoothstep(0.04, 0.42, blockShare);
    float lightLuma = dot(totalLight, NATURAL_LUMA);
    float dark = (1.0 - smoothstep(0.06, 0.34, lightLuma)) * torchFree
               * (1.0 - clamp(nightVision, 0.0, 1.0));
    if (dark <= 0.0) {
        return litColor;
    }
    float cLuma = dot(litColor, NATURAL_LUMA);
    vec3 scotopic = vec3(cLuma) * NaturalNormalizeLuma(vec3(0.84, 0.94, 1.16));
    return mix(litColor, scotopic, dark * 0.28);
#else
    return litColor;
#endif
}

#ifdef FOLIAGE_SSS
vec3 FoliageSssAdd(vec3 skyLight, vec3 sunVis, vec3 normal, vec3 viewDir, float skyLevel, float sssWeight) {
    float strength = sssWeight * smoothstep(0.45, 0.92, skyLevel);
#ifdef SANDSTORM_GLSL
    strength *= 1.0 - 0.65 * StormAmount();
#endif
    if (strength <= 0.0) {
        return vec3(0.0);
    }
    vec3 lightDir = SunPathLight();
    float voL = max(dot(viewDir, lightDir), 0.0);
    float voL2 = voL * voL;
    float backScatter = voL2 * (voL2 * voL * 0.85 + 0.25);
    float wrap = 0.22 * (1.0 - max(dot(normal, lightDir), 0.0));
    return skyLight * sunVis * foliageSssTint * (strength * (backScatter + wrap));
}
#endif

#endif

#endif
