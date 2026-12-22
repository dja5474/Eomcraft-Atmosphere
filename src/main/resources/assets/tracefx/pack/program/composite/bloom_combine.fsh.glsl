#include "/lib/settings.glsl"

uniform float viewWidth;
uniform float viewHeight;
#include "/lib/post/kit_bloom.glsl"

const bool colortex1MipmapEnabled = true;

uniform sampler2D colortex1;

in vec2 texcoord;

/* RENDERTARGETS: 1 */
layout(location = 0) out vec3 bloomColor;

void main() {
#ifndef BLOOM
    bloomColor = vec3(0.0);
#else
    bloomColor = kitBloomCombine(colortex1, texcoord);
#endif
}
