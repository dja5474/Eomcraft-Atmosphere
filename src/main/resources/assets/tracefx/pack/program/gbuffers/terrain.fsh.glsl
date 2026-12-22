#include "/lib/settings.glsl"
#if defined WEATHER_SANDSTORM || defined SAND_DRIFT
#define FRAME_TIME_UNIFORM
uniform float frameTimeCounter;
#include "/lib/atmosphere/sandstorm.glsl"
#endif
#include "/lib/lighting/shadows.glsl"
#ifdef FORWARD_BLOCK_LIGHT
#include "/lib/lighting/block_light.glsl"
#endif
#include "/lib/lighting/forward_light.glsl"

uniform sampler2D gtexture;
#include "/lib/lighting/lightmap.glsl"
#include "/lib/lighting/emissive_mask.glsl"
#ifndef TERRAIN_SOLID
uniform float alphaTestRef;
#endif

in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
in vec3 surfacePlayerPos;
in vec3 surfaceNormal;
in vec3 surfaceLighting;
in vec3 surfaceSky;
in vec3 surfaceSun;
flat in float surfacePlant;
flat in float foliageMarker;
flat in float blockEmission;
#ifdef FOLIAGE_SSS
flat in float foliageSss;
#endif

#ifdef RAIN_WETNESS
#include "/lib/common/biome_tint.glsl"
uniform vec3 fogColor;

float RainWetness(float skyLight) {
    float rain = rainStrength * (1.0 - clamp(airClimateWarm, 0.0, 1.0))
               * (1.0 - clamp(airClimateCold, 0.0, 1.0));
    return rain * smoothstep(0.80, 0.95, skyLight) * mix(0.35, 1.0, clamp(surfaceNormal.y, 0.0, 1.0));
}

vec3 ApplyWetness(vec3 surfaceColor, float wetness) {
    float luma = dot(surfaceColor, vec3(0.2126, 0.7152, 0.0722));
    vec3 wet = mix(vec3(luma), surfaceColor, 1.15) * 0.72;
    float grazing = pow(1.0 - abs(normalize(surfacePlayerPos).y), 4.0) * clamp(surfaceNormal.y, 0.0, 1.0);
    return mix(surfaceColor, wet + fogColor * 0.10 * grazing, wetness);
}
#endif

#ifdef SAND_DRIFT
#ifndef CAMERA_POSITION_UNIFORM
#define CAMERA_POSITION_UNIFORM
uniform vec3 cameraPosition;
#endif
uniform float thunderStrength;
#include "/lib/atmosphere/sand_drift.glsl"

flat in float driftSurface;

vec3 ApplySandDrift(vec3 surfaceColor) {
    TraceWind wind = GetTraceWind(frameTimeCounter, rainStrength, thunderStrength);
    float amount = SandDriftAmount(wind, lmcoord.y, length(surfacePlayerPos));
    if (amount <= 0.0) {
        return surfaceColor;
    }
    vec2 world = surfacePlayerPos.xz + mod(cameraPosition.xz, DRIFT_WRAP);
    return mix(surfaceColor, min(surfaceColor * 1.35, vec3(1.0)), SandDrift(world, wind, amount));
}
#endif

#ifdef FORWARD_BLOCK_LIGHT
#ifndef CAMERA_POSITION_UNIFORM
#define CAMERA_POSITION_UNIFORM
uniform vec3 cameraPosition;
#endif
#endif

#ifdef RC
/* RENDERTARGETS: 0,2,4,5,10 */
layout(location = 2) out vec4 rcAlbedo;
layout(location = 3) out vec4 rcNormal;
layout(location = 4) out vec4 rcLightInfo;
#else
/* RENDERTARGETS: 0,2 */
#endif
layout(location = 0) out vec4 color;
layout(location = 1) out vec4 foliageMask;

vec3 PackDepth24(float depth) {
    vec3 encoded = fract(depth * vec3(1.0, 255.0, 65025.0));
    encoded -= encoded.yzz * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0);
    return encoded;
}

void main() {
    vec4 rawTex = texture(gtexture, texcoord);
    bool emissive = blockEmission > 0.5;
    float glowMask = emissive ? EmissiveTexelMask(rawTex.rgb) : 0.0;
    color = rawTex * glcolor;
    vec4 lightColor = LightmapAt(lmcoord);
#ifndef TERRAIN_SOLID
    if (color.a * lightColor.a < alphaTestRef) {
        discard;
    }
#endif
#ifdef SAND_DRIFT
    if (driftSurface > 0.5) {
        color.rgb = ApplySandDrift(color.rgb);
    }
#endif
#ifdef RC
    vec3 unlitColor = color.rgb;
#endif
    vec4 skyOnlyLight = LightmapAt(vec2(0.5 / 16.0, lmcoord.y));
    float skyShare = 1.0 - glowMask;
    float blockLight = 0.0;
    float blockOnly = 0.0;
#ifdef RC
    bool selfLit = emissive;
#ifdef RC_COLORED_LIGHT
    if (!selfLit) {
        vec3 blockPart = max(lightColor.rgb - skyOnlyLight.rgb, 0.0);
        blockLight = max(blockPart.r, max(blockPart.g, blockPart.b));
        vec3 blockOnlyPart = max(LightmapAt(vec2(lmcoord.x, 0.5 / 16.0)).rgb
                               - LightmapAt(vec2(0.5 / 16.0)).rgb, 0.0);
        blockOnly = max(blockOnlyPart.r, max(blockOnlyPart.g, blockOnlyPart.b));
        lightColor = skyOnlyLight;
    }
#endif
#endif
#ifdef RAIN_WETNESS
    float wetness = RainWetness(lmcoord.y);
    if (wetness > 0.0) {
        color.rgb = ApplyWetness(color.rgb, wetness);
#ifdef RC
        unlitColor = ApplyWetness(unlitColor, wetness);
#endif
    }
#endif
    if (emissive && blockEmission < 11.5) {
        lightColor = mix(lightColor, vec4(1.0), glowMask);
    }
    vec3 worldNormal = normalize(surfaceNormal);
    bool isPlant = surfacePlant > 0.5;
    bool isLeaf = false;
#ifdef FOLIAGE_SSS
    isLeaf = foliageSss > 0.85;
#endif
    float reach = surfaceLighting.z * skyShare;
    vec3 sky = surfaceSky;
    vec3 sun = surfaceSun;
    if (glowMask > 0.0) {
        NaturalSunTerms(reach, sky, sun);
    }
    float facing = surfaceLighting.x;
    vec3 sunVis = vec3(1.0);
#ifdef SHADOWS
    sunVis = SunSurfaceVisibility(surfacePlayerPos, worldNormal, reach, facing, isPlant, isLeaf);
#endif
    vec3 direct = sun * (facing * sunVis);
    vec3 sunFactor = sky + direct;
#if defined SHADOWS && defined HDR
    float sunGain = sunAngle <= 0.5 ? float(HDR_SUN) : 1.0;
    vec3 sunLight = sky + direct * sunGain;
#else
    vec3 sunLight = sunFactor;
#endif
#ifdef FORWARD_BLOCK_LIGHT
    if (!emissive) {
        SetBlockSurface(surfacePlayerPos, isPlant ? vec3(0.0, 1.0, 0.0) : worldNormal, cameraPosition, false);
    }
#endif
    vec3 surfaceLight = ForwardLight(lightColor.rgb, skyOnlyLight.rgb, sunLight, !emissive, lmcoord.y, lmcoord.x);
#ifdef FOLIAGE_SSS
    if (!emissive && foliageSss > 0.0) {
        vec3 viewDir = surfacePlayerPos * inversesqrt(max(dot(surfacePlayerPos, surfacePlayerPos), 1.0e-6));
        surfaceLight += FoliageSssAdd(skyOnlyLight.rgb, sunVis, worldNormal, viewDir, lmcoord.y, foliageSss);
    }
#endif
    float dirShade = mix(surfaceLighting.y, 1.0, glowMask);
    color.rgb *= surfaceLight * dirShade;
    if (glowMask < 1.0) {
        color.rgb = mix(ApplyNightPurkinje(color.rgb, surfaceLight, lmcoord.x), color.rgb, glowMask);
    }
#ifdef HDR
    if (glowMask > 0.0) {
        float boost = abs(foliageMarker - 64.0 / 255.0) < 0.5 / 255.0 ? 1.0 : float(HDR_EMISSIVE);
        color.rgb *= mix(1.0, boost, glowMask);
    }
#endif
    color.a *= lightColor.a;
    foliageMask = vec4(PackDepth24(gl_FragCoord.z), foliageMarker);
#ifdef RC
    rcAlbedo = vec4(unlitColor, blockLight);
    rcNormal = vec4(worldNormal * 0.5 + 0.5, selfLit ? 0.0 : gl_FragCoord.z);
    float litShare = dot(sunFactor, NATURAL_LUMA);
#if defined SHADOWS && defined HDR
    vec3 fullSun = sky + sun * sunGain;
    litShare = clamp(dot(sunLight, NATURAL_LUMA) / max(dot(fullSun, NATURAL_LUMA), 1.0e-4), 0.0, 1.0);
#endif
    rcLightInfo = vec4(max(blockOnly, blockLight), dot(sunFactor, NATURAL_LUMA), lmcoord.y, litShare);
#endif
}
