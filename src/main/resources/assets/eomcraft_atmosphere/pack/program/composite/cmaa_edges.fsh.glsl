#include "/lib/settings.glsl"

#include "/lib/post/kit_cmaa.glsl"

uniform sampler2D colortex0;

/* RENDERTARGETS: 2 */
layout(location = 0) out vec4 CmaaEdges;

float CmaaLuma(ivec2 pixel, ivec2 lastPixel, int x, int y) {
    vec3 color = texelFetch(colortex0, clamp(CmaaTap(pixel, ivec2(x, y)), ivec2(0), lastPixel), 0).rgb;
    return dot(color, vec3(0.299, 0.587, 0.114));
}

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    ivec2 lastPixel = ivec2(viewWidth, viewHeight) - 1;
    CmaaEdges = vec4(0.0);
    float luma[9];
    luma[1] = CmaaLuma(pixel, lastPixel, 0, -1);
    luma[3] = CmaaLuma(pixel, lastPixel, -1, 0);
    luma[4] = CmaaLuma(pixel, lastPixel, 0, 0);
    luma[5] = CmaaLuma(pixel, lastPixel, 1, 0);
    luma[7] = CmaaLuma(pixel, lastPixel, 0, 1);
    vec4 contrast = abs(vec4(luma[1], luma[3], luma[5], luma[7]) - luma[4]);
    if (all(lessThanEqual(contrast, vec4(CMAA_THRESHOLD)))) {
        return;
    }
    luma[0] = CmaaLuma(pixel, lastPixel, -1, -1);
    luma[2] = CmaaLuma(pixel, lastPixel, 1, -1);
    luma[6] = CmaaLuma(pixel, lastPixel, -1, 1);
    luma[8] = CmaaLuma(pixel, lastPixel, 1, 1);
    CmaaEdges.r = float(CmaaEdgeBits(luma)) / 255.0;
}
