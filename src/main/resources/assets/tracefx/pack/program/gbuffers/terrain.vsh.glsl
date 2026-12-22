#extension GL_ARB_shader_image_load_store : enable

#include "/lib/settings.glsl"
#include "/lib/common/block_ids.glsl"
#if defined WEATHER_SANDSTORM || defined SAND_DRIFT
#include "/lib/atmosphere/sandstorm.glsl"
#endif
#include "/lib/lighting/natural_light.glsl"
#ifdef WAVING_PLANTS
#include "/lib/common/waving.glsl"
#endif

in vec2 mc_Entity;
in vec4 at_midBlock;

uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
#ifdef WAVING_PLANTS
uniform mat4 gbufferModelView;
uniform vec3 relativeEyePosition;
uniform float frameTimeCounter;
uniform float thunderStrength;
#endif

out vec2 lmcoord;
out vec2 texcoord;
out vec4 glcolor;
out vec3 surfacePlayerPos;
out vec3 surfaceNormal;
out vec3 surfaceLighting;
out vec3 surfaceSky;
out vec3 surfaceSun;
flat out float surfacePlant;
flat out float foliageMarker;
flat out float blockEmission;
#ifdef FOLIAGE_SSS
flat out float foliageSss;
#endif

#ifdef SAND_DRIFT
flat out float driftSurface;
#endif

#if defined FLOOD_ACTIVE && defined RC_LIGHT_CACHE && defined IRIS_FEATURE_BLOCK_EMISSION_ATTRIBUTE
in vec4 mc_midTexCoord;
uniform sampler2D gtexture;
#define RC_FAR_EMITTER_MARKS
#include "/lib/rc/rc_emitter.glsl"
#include "/lib/rc/rc_emissive_hue.glsl"
#endif

float FoliageMarkerFromBlockId(float blockId) {
    return IsFoliageId(blockId) ? 1.0 : 0.0;
}

void main() {
    vec4 viewPosition = gl_ModelViewMatrix * gl_Vertex;
    gl_Position = ftransform();
#ifdef WAVING_PLANTS
    int waveKind = WaveKind(mc_Entity.x);
    if (waveKind != WAVE_NONE) {
        vec3 vertexPlayer = (gbufferModelViewInverse * viewPosition).xyz;
        vec3 vertexWorld = vertexPlayer + cameraPosition;
        vec3 blockPlayer = vertexPlayer + at_midBlock.xyz / 64.0;
        vec3 offset = WaveOffset(vertexWorld, blockPlayer + cameraPosition, waveKind, 0.5 - at_midBlock.y / 64.0,
                                 blockPlayer + relativeEyePosition,
                                 GetTraceWind(frameTimeCounter, rainStrength, thunderStrength));
        viewPosition.xyz += mat3(gbufferModelView) * offset;
        gl_Position = gl_ProjectionMatrix * viewPosition;
    }
#endif
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor = gl_Color;
    surfacePlayerPos = (gbufferModelViewInverse * viewPosition).xyz;
    surfaceNormal = mat3(gbufferModelViewInverse) * normalize(gl_NormalMatrix * gl_Normal);
    bool thinPlant = abs(gl_Normal.y) < 0.01 && abs(abs(gl_Normal.x) - abs(gl_Normal.z)) < 0.01;
    surfacePlant = (thinPlant || IsPlantId(mc_Entity.x)) ? 1.0 : 0.0;
    bool isLeaf = false;
#ifdef FOLIAGE_SSS
    isLeaf = IsLeavesId(mc_Entity.x);
    foliageSss = isLeaf ? 1.0 : (IsPlantId(mc_Entity.x) ? 0.75 : 0.0);
#endif
    float reach = NaturalSunReach(lmcoord.y, 1.0);
    NaturalSunTerms(reach, surfaceSky, surfaceSun);
    surfaceLighting = vec3(NaturalSunFacing(surfaceNormal, surfacePlant > 0.5, isLeaf),
                           SurfaceDirectionalShade(surfaceNormal, lmcoord.y, surfacePlant > 0.5), reach);
    foliageMarker = FoliageMarkerFromBlockId(mc_Entity.x);
    if (mc_Entity.x == BLOCK_SNOW || mc_Entity.x == BLOCK_SNOW_LAYER) {
        foliageMarker = 0.30;
    }
    if (mc_Entity.x == BLOCK_WEB) {
        foliageMarker = 97.0 / 255.0;
    }
#ifdef HDR
    if (mc_Entity.x == BLOCK_LAVA) {
        foliageMarker = 64.0 / 255.0;
    }
#endif
#ifdef SAND_DRIFT
    driftSurface = mc_Entity.x == BLOCK_SAND && gl_Normal.y > 0.5 ? 1.0 : 0.0;
#endif
#ifdef IRIS_FEATURE_BLOCK_EMISSION_ATTRIBUTE
    blockEmission = at_midBlock.w < 1.5 ? 0.0 : at_midBlock.w;
#else
    blockEmission = IsSmallLightId(mc_Entity.x) ? 14.0 : 0.0;
#endif
#ifdef RC_FAR_EMITTER_MARKS
    if (blockEmission > 0.5) {
        vec3 playerPos = (gbufferModelViewInverse * (gl_ModelViewMatrix * gl_Vertex)).xyz;
        vec3 tint = gl_Color.rgb / max(max(gl_Color.r, gl_Color.g), max(gl_Color.b, 1.0e-3));
        vec3 hue = RcFixedEmitterColor(mc_Entity.x);
        if (hue.r < 0.0) {
            hue = RcEmissiveHueQuick(gtexture, mc_midTexCoord.xy, abs(texcoord - mc_midTexCoord.xy)) * tint;
        }
        RcMarkFarEmitter(playerPos + at_midBlock.xyz / 64.0, blockEmission, hue);
    }
#endif
}
