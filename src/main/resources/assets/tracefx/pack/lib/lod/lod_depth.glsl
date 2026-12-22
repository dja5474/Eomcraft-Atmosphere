#ifndef LOD_DEPTH_GLSL
#define LOD_DEPTH_GLSL

#if defined DISTANT_HORIZONS
#define LOD_TERRAIN
uniform sampler2D dhDepthTex0;
uniform mat4 dhProjectionInverse;
uniform int dhRenderDistance;
#define LOD_DEPTH_TEXTURE dhDepthTex0
#define LOD_PROJECTION_INVERSE dhProjectionInverse

float LodRenderDistance() {
    return float(dhRenderDistance);
}
#elif defined VOXY
#define LOD_TERRAIN
uniform sampler2D vxDepthTexOpaque;
uniform mat4 vxProjInv;
uniform int vxRenderDistance;
#define LOD_DEPTH_TEXTURE vxDepthTexOpaque
#define LOD_PROJECTION_INVERSE vxProjInv

float LodRenderDistance() {
    return float(vxRenderDistance) * 16.0;
}
#endif

#ifdef LOD_TERRAIN
float LodSurfaceDepth(ivec2 pixel, vec2 uv, float depth) {
    if (depth < 1.0 - 1.0e-6) {
        return depth;
    }
    float lodDepth = texelFetch(LOD_DEPTH_TEXTURE, pixel, 0).r;
    if (lodDepth >= 1.0) {
        return depth;
    }
    vec4 view = LOD_PROJECTION_INVERSE * vec4(vec3(uv, lodDepth) * 2.0 - 1.0, 1.0);
    return -length(view.xyz / view.w);
}
#endif

#endif
