#include "/lib/settings.glsl"

#ifdef VANILLA_PARTICLES
out vec2 lmcoord;
out vec2 texcoord;
out vec4 glcolor;

#ifdef FORWARD_BLOCK_LIGHT
uniform mat4 gbufferModelViewInverse;

out vec3 blockLightPlayer;
#endif

void main() {
    gl_Position = ftransform();
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor = gl_Color;
#ifdef FORWARD_BLOCK_LIGHT
    blockLightPlayer = (gbufferModelViewInverse * (gl_ModelViewMatrix * gl_Vertex)).xyz;
#endif
}
#else
void main() {
    gl_Position = ftransform();
}
#endif
