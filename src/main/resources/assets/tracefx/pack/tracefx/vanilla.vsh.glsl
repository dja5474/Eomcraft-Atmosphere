// Gives Trace's vertex shaders the values of the game's own vertex format.
in vec3 Position;
in vec4 Color;
#ifndef TFX_NO_TEXTURE
in vec2 UV0;
#endif
#ifdef TFX_LIGHT
in ivec2 UV2;
#endif
#ifdef TFX_NORMAL
in vec3 Normal;
#endif
#ifdef TFX_OVERLAY
in ivec2 UV1;
uniform sampler2D Sampler1;
#endif
#ifdef TFX_ENTITY
flat out vec4 entityColor;
#endif

uniform mat4 ModelViewMat;
uniform mat4 ProjMat;
uniform vec4 ColorModulator;
uniform vec3 ChunkOffset;
uniform int tfxHand;

#define tfx_Vertex vec4(Position + ChunkOffset, 1.0)
#define tfx_Color (Color * ColorModulator)
#ifdef TFX_NO_TEXTURE
#define tfx_MultiTexCoord0 vec4(0.0, 0.0, 0.0, 1.0)
#else
#define tfx_MultiTexCoord0 vec4(UV0, 0.0, 1.0)
#endif
#if defined TFX_FULL_BRIGHT || !defined TFX_LIGHT
#define tfx_MultiTexCoord1 vec4(0.96875, 0.96875, 0.0, 1.0)
#else
#define tfx_MultiTexCoord1 vec4((clamp(vec2(UV2), 0.0, 240.0) + 8.0) / 256.0, 0.0, 1.0)
#endif
#ifdef TFX_NORMAL
#define tfx_Normal Normal
#else
#define tfx_Normal vec3(0.0, 1.0, 0.0)
#endif
// The game keeps the view bobbing of the world in the projection, and that of the hand in the vertices.
#define tfx_ModelViewMatrix (tfxHand != 0 ? ModelViewMat : tfxBob * ModelViewMat)
#define tfx_ProjectionMatrix (tfxHand != 0 ? ProjMat : ProjMat * tfxBobInverse)
#define tfx_NormalMatrix mat3(tfx_ModelViewMatrix)
const mat4 tfx_TextureMatrix[2] = mat4[2](mat4(1.0), mat4(1.0));

vec4 tfx_ftransform() {
    return ProjMat * ModelViewMat * vec4(Position + ChunkOffset, 1.0);
}

#ifdef TFX_CHUNK
#include "/tracefx/block_lookup.glsl"
#endif

void tfx_traceMain();

void main() {
#ifdef TFX_CHUNK
    TfxLookupBlock(UV0, Normal, (gbufferModelViewInverse * (tfx_ModelViewMatrix * tfx_Vertex)).xyz);
#endif
#ifdef TFX_OVERLAY
    vec4 overlay = texelFetch(Sampler1, UV1, 0);
    entityColor = vec4(overlay.rgb, 1.0 - overlay.a);
#elif defined TFX_ENTITY
    entityColor = vec4(0.0);
#endif
    tfx_traceMain();
}
