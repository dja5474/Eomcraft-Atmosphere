#include "/lib/settings.glsl"

#include "/lib/post/kit_cmaa.glsl"
#include "/lib/post/kit_temporal.glsl"

uniform sampler2D colortex0;

in vec2 texcoord;

/* RENDERTARGETS: 0,12 */
layout(location = 0) out vec4 Color;
layout(location = 1) out vec4 History;

/*
const int colortex12Format = RGBA8;
const bool colortex12Clear = false;
*/

vec3 CmaaColor(ivec2 pixel, ivec2 lastPixel, ivec2 offset) {
    return texelFetch(colortex0, clamp(CmaaTap(pixel, offset), ivec2(0), lastPixel), 0).rgb;
}

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    Color = texelFetch(colortex0, pixel, 0);
    bool edgePixel;
    vec4 weights = CmaaBlendWeights(pixel, edgePixel);
    float blend = dot(weights, vec4(1.0));
    if (blend > 0.0) {
        ivec2 lastPixel = ivec2(viewWidth, viewHeight) - 1;
        vec3 mixed = Color.rgb * (1.0 - blend);
        mixed += weights.x * CmaaColor(pixel, lastPixel, ivec2(-1, 0));
        mixed += weights.y * CmaaColor(pixel, lastPixel, ivec2(0, -1));
        mixed += weights.z * CmaaColor(pixel, lastPixel, ivec2(1, 0));
        mixed += weights.w * CmaaColor(pixel, lastPixel, ivec2(0, 1));
        Color.rgb = mixed;
    }
    Color.rgb = TemporalResolve(colortex0, pixel, texcoord, Color.rgb, edgePixel ? 1.0 : 0.0);
    History = vec4(Color.rgb, 1.0);
}
