#include "/lib/settings.glsl"
#include "/lib/common/sun_path.glsl"

uniform mat4 gbufferModelViewInverse;
uniform int renderStage;

out vec2 texCoord;
out vec4 vertexColor;
out vec3 viewPosition;

void main() {
    viewPosition = (gl_ModelViewMatrix * gl_Vertex).xyz;
#if SUN_SEASONS > 0 && defined MC_RENDER_STAGE_SUN && defined MC_RENDER_STAGE_MOON
    if (renderStage == MC_RENDER_STAGE_SUN || renderStage == MC_RENDER_STAGE_MOON) {
        viewPosition = SunPathFromIris(mat3(gbufferModelViewInverse) * viewPosition) * mat3(gbufferModelViewInverse);
    }
#endif
    gl_Position = gl_ProjectionMatrix * vec4(viewPosition, 1.0);
    texCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vertexColor = gl_Color;
}
