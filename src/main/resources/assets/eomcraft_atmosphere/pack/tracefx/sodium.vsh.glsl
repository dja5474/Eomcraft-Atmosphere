// Gives Trace's vertex shaders the values of the chunk vertices of Embeddium and Rubidium.
uniform vec3 u_RegionOffset;
uniform int u_FogShape;
uniform sampler2D u_LightTex;

vec3 tfxPosition;
vec2 tfxUv;
out vec3 tfxPlayer;
flat out uint tfxMaterial;

#define tfx_Vertex vec4(tfxPosition, 1.0)
#ifdef TFX_EMBEDDIUM
#define tfxSection _draw_id
#define tfxMaterialBits _material_params
#define tfxBlockUv _vert_tex_diffuse_coord
#define tfxBlockLight clamp(vec2(_vert_tex_light_coord) / 256.0, vec2(0.5 / 16.0), vec2(15.5 / 16.0))
#ifdef USE_VANILLA_COLOR_FORMAT
#define tfx_Color _vert_color
#else
#define tfx_Color vec4(_vert_color.rgb * _vert_color.a, 1.0)
#endif
#else
#define tfxSection _vert_mesh_id
#define tfxMaterialBits _vert_material
#define tfxBlockUv _vert_tex_coord
#define tfxBlockLight ((vec2(_vert_light) + 0.5) / 16.0)
#define tfx_Color vec4(_vert_color, 1.0)
#endif
#define tfx_MultiTexCoord0 vec4(tfxUv, 0.0, 1.0)
#define tfx_MultiTexCoord1 vec4(tfxBlockLight, 0.0, 1.0)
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

void tfx_traceMain();

void main() {
    _vert_init();
    uvec3 section = uvec3(tfxSection) >> uvec3(5u, 0u, 2u) & uvec3(7u, 3u, 7u);
    tfxPosition = _vert_position + u_RegionOffset + vec3(section) * 16.0;
    tfxUv = tfxBlockUv;
    tfxMaterial = tfxMaterialBits;
    // Same space as the camera-relative positions of the other shaders, without the bobbing.
    tfxPlayer = (gbufferModelViewInverse * (tfx_ModelViewMatrix * vec4(tfxPosition, 1.0))).xyz;
    TfxLookupBlock(tfxUv, vec3(0.0), tfxPlayer);
    tfx_traceMain();
    // Sodium insists on finding these uniforms.
    if (u_FogShape == 77777) {
        gl_Position += texelFetch(u_LightTex, ivec2(0), 0);
    }
}
