#extension GL_ARB_shader_image_load_store : enable

#include "/lib/settings.glsl"
#ifdef ENTITY_SHADOWS
#define SHADOW_SMOOTH_LOOKUP
#endif
#ifdef WEATHER_SANDSTORM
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
uniform float alphaTestRef;

in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
in vec3 surfacePlayerPos;
in vec3 surfaceNormal;
flat in float surfacePlant;
flat in float noLightmapFlag;

#if !defined CAMERA_POSITION_UNIFORM && (defined VOXELS_ACTIVE || defined FORWARD_BLOCK_LIGHT)
#define CAMERA_POSITION_UNIFORM
uniform vec3 cameraPosition;
#endif

#ifdef VOXELS_ACTIVE
in vec3 rcViewPosition;

uniform mat4 gbufferModelViewInverse;
#ifndef CLRWL
#define RC_EMITTER_MARKS
#endif
#include "/lib/rc/rc_emitter.glsl"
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
layout(location = 1) out vec4 entityMask;

vec3 PackDepth24(float depth) {
    vec3 encoded = fract(depth * vec3(1.0, 255.0, 65025.0));
    encoded -= encoded.yzz * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0);
    return encoded;
}

void main() {
    bool noLightmap = noLightmapFlag > 0.5;
    vec4 rawTex = texture(gtexture, texcoord);
#ifdef HDR
    float noLmGlow = noLightmap ? EmissiveTexelMask(rawTex.rgb) : 0.0;
#endif
#ifdef CLRWL
    vec2 lmcoord;
    float flywheelAo;
    vec4 flywheelOverlay;
    clrwl_computeFragment(rawTex, color, lmcoord, flywheelAo, flywheelOverlay);
    color.rgb = mix(color.rgb, flywheelOverlay.rgb, flywheelOverlay.a);
    vec4 rawLight = LightmapAtChecked(lmcoord);
    vec4 lightColor = noLightmap ? vec4(1.0) : rawLight;
#else
    color = rawTex * glcolor;
    vec4 rawLight = LightmapAtChecked(lmcoord);
    vec4 lightColor = noLightmap ? vec4(1.0) : rawLight;
    if (color.a * lightColor.a < alphaTestRef) {
        discard;
    }
#endif
#ifdef VOXELS_ACTIVE
    vec3 unlitColor = color.rgb;
#endif
    vec4 rawSky = LightmapAt(vec2(0.5 / 16.0, lmcoord.y));
    vec4 skyOnlyLight = noLightmap ? vec4(0.0, 0.0, 0.0, 1.0) : rawSky;
    bool fullBright = noLightmap || lmcoord.x > 0.95;
    float skyShare = fullBright ? 0.0 : 1.0;
    float blockLight = 0.0;
    float blockOnly = 0.0;
#ifdef RC
    bool selfLit = fullBright;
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
    vec3 worldNormal = normalize(surfaceNormal);
    if (!gl_FrontFacing) {
        worldNormal = -worldNormal;
    }
    bool isPlant = surfacePlant > 0.5;
    float reach = NaturalSunReach(lmcoord.y, skyShare);
    float facing = reach > 0.0 ? NaturalSunFacing(worldNormal, isPlant, false) : 0.0;
    vec3 sunVis = vec3(1.0);
#ifdef SHADOWS
    vec3 sunFactor = SunSurfaceFactor(surfacePlayerPos, worldNormal, reach, facing,
                                      isPlant, false, sunVis);
#else
    vec3 sunFactor = NaturalSurfaceSun(reach, facing, sunVis);
#endif
    vec3 sunLight = sunFactor;
#if defined SHADOWS && defined HDR
    sunLight = SunHdrFactorReach(sunFactor, reach);
#endif
#ifdef FORWARD_BLOCK_LIGHT
    if (!fullBright) {
        SetBlockSurface(surfacePlayerPos, worldNormal, cameraPosition, false);
    }
#endif
    vec3 surfaceLight = ForwardLight(lightColor.rgb, skyOnlyLight.rgb, sunLight, !fullBright, lmcoord.y, lmcoord.x);
    float dirShade = fullBright ? 1.0 : SurfaceDirectionalShade(worldNormal, lmcoord.y, isPlant);
    color.rgb *= surfaceLight * dirShade;
    if (!fullBright) {
        color.rgb = ApplyNightPurkinje(color.rgb, surfaceLight, lmcoord.x);
    }
#ifdef HDR
    if (noLightmap) {
        color.rgb *= mix(1.0, float(HDR_EMISSIVE), noLmGlow);
    }
#endif
    color.a *= lightColor.a;

    entityMask = vec4(PackDepth24(gl_FragCoord.z), 0.5);
#ifdef RC
    rcAlbedo = vec4(unlitColor, blockLight);
    rcNormal = vec4(worldNormal * 0.5 + 0.5, selfLit ? 0.0 : gl_FragCoord.z);
    float litShare = dot(sunFactor, NATURAL_LUMA);
#if defined SHADOWS && defined HDR
    litShare = SunHdrLitShare(sunLight, lmcoord.y, skyShare, 1.0);
#endif
    rcLightInfo = vec4(max(blockOnly, blockLight), dot(sunFactor, NATURAL_LUMA), lmcoord.y, litShare);
#endif
#ifdef RC_EMITTER_MARKS
    if (fullBright) {
        RcMarkEmitter(unlitColor, rcViewPosition, worldNormal);
    }
#endif
}
