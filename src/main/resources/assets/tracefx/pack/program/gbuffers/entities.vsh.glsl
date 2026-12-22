#include "/lib/settings.glsl"

uniform mat4 gbufferModelViewInverse;
uniform int entityId;
uniform sampler2D lightmap;

out vec2 lmcoord;
flat out int lightning;
out vec2 texcoord;
out vec4 glcolor;
out vec3 surfacePlayerPos;
out vec3 surfaceNormal;
flat out float surfacePlant;
flat out float noLightmapFlag;

void main() {
    vec4 viewPosition = gl_ModelViewMatrix * gl_Vertex;
    gl_Position = ftransform();
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor = gl_Color;
    lightning = entityId == 10200 ? 1 : 0;
    surfacePlayerPos = (gbufferModelViewInverse * viewPosition).xyz;
    surfaceNormal = mat3(gbufferModelViewInverse) * normalize(gl_NormalMatrix * gl_Normal);
    bool thinPlant = abs(gl_Normal.y) < 0.01 && abs(abs(gl_Normal.x) - abs(gl_Normal.z)) < 0.01;
    surfacePlant = thinPlant ? 1.0 : 0.0;
    noLightmapFlag = all(greaterThanEqual(textureSize(lightmap, 0), ivec2(16))) ? 0.0 : 1.0;
}
