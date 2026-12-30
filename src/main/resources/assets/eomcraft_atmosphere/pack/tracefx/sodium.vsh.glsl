// Gives Trace's vertex shaders the values of Sodium's chunk vertices.
uniform vec3 u_RegionOffset;
uniform vec2 u_TexCoordShrink;
uniform int u_FogShape;
uniform sampler2D u_LightTex;

vec3 tfxPosition;
vec2 tfxUv;
out vec3 tfxPlayer;
flat out uint tfxMaterial;

#define tfx_Vertex vec4(tfxPosition, 1.0)
#define tfx_Color _vert_color
#define tfx_MultiTexCoord0 vec4(tfxUv, 0.0, 1.0)
#define tfx_MultiTexCoord1 vec4(_vert_tex_light_coord, 0.0, 1.0)
// Sodium's vertices carry no normal, the fragment shader works it out.
#define tfx_Normal vec3(0.0, 1.0, 0.0)
#define tfx_ModelViewMatrix (tfxBob * u_ModelViewMatrix)
#define tfx_ProjectionMatrix (u_ProjectionMatrix * tfxBobInverse)
#define tfx_NormalMatrix mat3(tfx_ModelViewMatrix)
const mat4 tfx_TextureMatrix[2] = mat4[2](mat4(1.0), mat4(1.0));

vec4 tfx_ftransform() {
    return u_ProjectionMatrix * u_ModelViewMatrix * vec4(tfxPosition, 1.0);
}

#include "/tracefx/block_lookup.glsl"
