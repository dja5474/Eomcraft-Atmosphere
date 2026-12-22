#extension GL_ARB_shader_image_load_store : enable

#include "/lib/settings.glsl"

uniform mat4 gbufferModelViewInverse;
uniform sampler2D lightmap;

out vec2 lmcoord;
out vec2 texcoord;
out vec4 glcolor;
out vec3 surfacePlayerPos;
out vec3 surfaceNormal;
flat out float surfacePlant;
flat out float noLightmapFlag;

#if defined HAND_PASS && defined VOXELS_ACTIVE && defined RC_HANDHELD_LIGHT
#define HAND_HUE_WRITER
#include "/lib/rc/rc_emissive_hue.glsl"
#include "/lib/rc/rc_hand_hue.glsl"
in vec4 mc_midTexCoord;
uniform sampler2D gtexture;
uniform int frameCounter;
uniform bool isRightHanded;
layout(r32ui) uniform uimage3D rcEmitterImg;
#endif

void main() {
    gl_Position = ftransform();
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor = gl_Color;
    surfacePlayerPos = (gbufferModelViewInverse * (gl_ModelViewMatrix * gl_Vertex)).xyz;
    surfaceNormal = mat3(gbufferModelViewInverse) * normalize(gl_NormalMatrix * gl_Normal);
    bool thinPlant = abs(gl_Normal.y) < 0.01 && abs(abs(gl_Normal.x) - abs(gl_Normal.z)) < 0.01;
    surfacePlant = thinPlant ? 1.0 : 0.0;
    noLightmapFlag = all(greaterThanEqual(textureSize(lightmap, 0), ivec2(16))) ? 0.0 : 1.0;
#ifdef HAND_HUE_WRITER
    float viewX = (gl_ModelViewMatrix * gl_Vertex).x;
    if (abs(viewX) < 0.2) {
        imageStore(rcEmitterImg, RcHandBusySlot(frameCounter), uvec4(1u));
    } else if ((gl_VertexID & 3) == 0) {
        vec2 hueMid = (gl_TextureMatrix[0] * vec4(mc_midTexCoord.xy, 0.0, 1.0)).xy;
        float glow;
        vec3 hue = RcEmissiveHue(gtexture, hueMid, abs(texcoord - hueMid), glow);
        if (glow > 0.3) {
            int side = (viewX > 0.0) == isRightHanded ? 0 : 1;
            imageAtomicMax(rcEmitterImg, RcHandSlot(side, frameCounter), RcPackHandHue(hue, glow));
        }
    }
#endif
}
