#include "/lib/settings.glsl"
#ifdef ENTITY_SHADOWS
#define SHADOW_SMOOTH_LOOKUP
#endif
#include "/lib/lighting/shadows.glsl"
#ifdef FORWARD_BLOCK_LIGHT
#ifndef CAMERA_POSITION_UNIFORM
#define CAMERA_POSITION_UNIFORM
uniform vec3 cameraPosition;
#endif
#include "/lib/lighting/block_light.glsl"
#endif
#include "/lib/lighting/forward_light.glsl"
#include "/lib/lighting/item_glow.glsl"
#ifdef RC
#include "/lib/rc/rc_common.glsl"
#include "/lib/rc/rc_surface_light.glsl"
#endif

uniform sampler2D gtexture;
#include "/lib/lighting/lightmap.glsl"
uniform float alphaTestRef;
#ifndef HAND_PASS
uniform vec4 entityColor;
#endif

in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
in vec3 surfacePlayerPos;
in vec3 surfaceNormal;
flat in float surfacePlant;
flat in float noLightmapFlag;

#ifdef HAND_PASS
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 color;
#else
/* RENDERTARGETS: 0,2 */
layout(location = 0) out vec4 color;
layout(location = 1) out vec4 entityMask;

vec3 PackDepth24(float depth) {
    vec3 encoded = fract(depth * vec3(1.0, 255.0, 65025.0));
    encoded -= encoded.yzz * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0);
    return encoded;
}
#endif

void main() {
    bool noLightmap = noLightmapFlag > 0.5;
    color = texture(gtexture, texcoord) * glcolor;
    if (color.a < alphaTestRef) {
        discard;
    }
#ifdef HDR
    vec3 itemAlbedo = color.rgb;
#endif
    vec4 rawLight = LightmapAtChecked(lmcoord);
    vec4 lightColor = noLightmap ? vec4(1.0) : rawLight;
#ifdef HAND_PASS
    bool text = false;
#else
    bool text = textureSize(gtexture, 0) == ivec2(256) || all(lessThan(glcolor.rgb, vec3(0.002)));
#endif
    bool fullBright = noLightmap || lmcoord.x > 0.95;
    vec4 rawSky = LightmapAt(vec2(0.5 / 16.0, lmcoord.y));
    vec4 skyOnlyLight = noLightmap ? vec4(0.0, 0.0, 0.0, 1.0) : rawSky;
    float skyShare = fullBright ? 0.0 : 1.0;
#ifdef RC
    bool relit = !text && !fullBright;
    vec3 unlitColor = color.rgb;
    float blockLight = 0.0;
    float blockOnly = 0.0;
#ifdef RC_COLORED_LIGHT
    if (relit) {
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
    bool litEntity = !text && !fullBright;
    float reach = NaturalSunReach(lmcoord.y, skyShare);
    float facing = reach > 0.0 ? NaturalEntityFacing(worldNormal) : 0.0;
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
    if (litEntity) {
#ifdef HAND_PASS
        SetBlockSurface(surfacePlayerPos, worldNormal, cameraPosition, true);
#else
        SetBlockSurface(surfacePlayerPos, worldNormal, cameraPosition, false);
#endif
    }
#endif
    vec3 surfaceLight = ForwardLight(lightColor.rgb, skyOnlyLight.rgb, sunLight, litEntity, lmcoord.y, lmcoord.x);
    float dirShade = litEntity ? SurfaceDirectionalShade(worldNormal, lmcoord.y, isPlant) : 1.0;
    color.rgb *= surfaceLight * dirShade;
    if (litEntity) {
        color.rgb = ApplyNightPurkinje(color.rgb, surfaceLight, lmcoord.x);
    }
    color.a *= lightColor.a;
#ifndef HAND_PASS
    color.rgb = mix(color.rgb, entityColor.rgb, entityColor.a);
#ifdef RC
    unlitColor = mix(unlitColor, entityColor.rgb, entityColor.a);
#endif
#endif
#ifdef RC
    if (relit) {
        rcEntitySurface = true;
#ifdef HAND_PASS
        rcHolderSurface = true;
#endif
        vec3 n = worldNormal;
        vec4 albedoInfo = vec4(unlitColor, blockLight);
        float litShare = dot(sunFactor, NATURAL_LUMA);
#if defined SHADOWS && defined HDR
        litShare = SunHdrLitShare(sunLight, lmcoord.y, skyShare, 1.0);
#endif
        vec4 lightInfo = vec4(max(blockOnly, blockLight), dot(sunFactor, NATURAL_LUMA), lmcoord.y, litShare);
        vec3 lit = RcSurfaceLight(color.rgb, albedoInfo, lightInfo, n, surfacePlayerPos,
                                  RcSurfaceBounce(surfacePlayerPos, n));
        color.rgb = RcBloomGate(lit, color.rgb);
    }
#endif
#ifdef HDR
    bool glowItem = !text && IsGlowItem();
    if (glowItem) {
        color.rgb = ItemGlow(color.rgb, itemAlbedo);
    }
#endif
#ifndef HAND_PASS
    float maskAlpha = text ? 112.0 / 255.0 : 0.45;
#ifdef HDR
    if (glowItem) {
        maskAlpha = 116.0 / 255.0;
    }
#endif
    entityMask = vec4(PackDepth24(gl_FragCoord.z), maskAlpha);
#endif
}
