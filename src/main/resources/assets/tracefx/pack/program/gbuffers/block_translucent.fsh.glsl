#extension GL_ARB_shader_image_load_store : enable

#include "/lib/settings.glsl"
#include "/lib/lighting/shadows.glsl"
#if (defined VOXELS_ACTIVE || defined FORWARD_BLOCK_LIGHT) && !defined CAMERA_POSITION_UNIFORM
#define CAMERA_POSITION_UNIFORM
uniform vec3 cameraPosition;
#endif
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

#ifdef VOXELS_ACTIVE
in vec3 rcViewPosition;

uniform mat4 gbufferModelViewInverse;
#ifndef CLRWL
#define RC_EMITTER_MARKS
#endif
#include "/lib/rc/rc_emitter.glsl"
#endif

/* RENDERTARGETS: 0,2 */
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
#else
    color = rawTex * glcolor;
#endif
    vec4 rawLight = LightmapAtChecked(lmcoord);
    vec4 lightColor = noLightmap ? vec4(1.0) : rawLight;
    bool fullBright = noLightmap || lmcoord.x > 0.95;
    bool signText = textureSize(gtexture, 0) == ivec2(256);
    float skyShare = fullBright ? 0.0 : 1.0;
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
    if (!fullBright && !signText) {
        SetBlockSurface(surfacePlayerPos, worldNormal, cameraPosition, false);
    }
#endif
    vec3 rawSky = LightmapAt(vec2(0.5 / 16.0, lmcoord.y)).rgb;
    vec3 surfaceLight = ForwardLight(lightColor.rgb,
                                     noLightmap ? vec3(0.0) : rawSky,
                                     sunLight, false, lmcoord.y, lmcoord.x);
    if (!fullBright && !signText) {
        surfaceLight = NaturalCaveFloor(surfaceLight, lmcoord.y, lmcoord.x);
    }
    float dirShade = (fullBright || signText) ? 1.0 : SurfaceDirectionalShade(worldNormal, lmcoord.y, isPlant);
    color.rgb *= surfaceLight * dirShade;
    if (!fullBright && !signText) {
        color.rgb = ApplyNightPurkinje(color.rgb, surfaceLight, lmcoord.x);
    }
#ifdef HDR
    if (noLightmap && !signText) {
        color.rgb *= mix(1.0, float(HDR_EMISSIVE), noLmGlow);
    }
#endif
    color.a *= lightColor.a;
#ifndef CLRWL
    if (color.a < alphaTestRef) {
        discard;
    }
#endif

#ifdef CLRWL
    entityMask = vec4(PackDepth24(gl_FragCoord.z), 0.5);
#else
    entityMask = vec4(PackDepth24(gl_FragCoord.z), signText ? 112.0 / 255.0 : 0.5);
#endif
#ifdef RC_EMITTER_MARKS
    if (fullBright) {
        RcMarkEmitter(color.rgb, rcViewPosition, worldNormal);
    }
#endif
}
