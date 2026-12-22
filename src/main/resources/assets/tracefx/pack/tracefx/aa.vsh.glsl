#include "/lib/post/kit_settings.glsl"

// composite15.vsh of Trace: the reprojection for the temporal part of the anti-aliasing.
out vec2 texcoord;
#if ANTIALIASING >= 2
flat out mat4 temporalPrevFromView;
flat out float temporalActive;
#endif

void main() {
    vec2 corner = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
    texcoord = corner;
    gl_Position = vec4(corner * 2.0 - 1.0, 0.0, 1.0);
#if ANTIALIASING >= 2
    vec3 shift = cameraPosition - previousCameraPosition;
    mat4 worldToPrev = gbufferPreviousModelView;
    worldToPrev[3].xyz += mat3(gbufferPreviousModelView) * shift;
    temporalPrevFromView = gbufferPreviousProjection * (worldToPrev * gbufferModelViewInverse);
    temporalActive = dot(shift, shift) <= 256.0 ? 1.0 : 0.0;
#endif
}
