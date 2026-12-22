#include "/lib/settings.glsl"

#include "/lib/post/kit_cmaa.glsl"

/* RENDERTARGETS: 2 */
layout(location = 0) out vec4 CmaaShapes;

void main() {
    CmaaShapes = CmaaShape(ivec2(gl_FragCoord.xy));
}
