#include "/lib/post/kit_mood.glsl"

uniform sampler2D colortex0;

layout(location = 0) out vec4 sceneOutput;

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    sceneOutput = vec4(ApplyScreenMood(texelFetch(colortex0, pixel, 0).rgb, pixel), 1.0);
}
