#include "/lib/settings.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D colortex14;
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
uniform float viewWidth;
uniform float viewHeight;
uniform int isEyeInWater;
uniform mat4 gbufferProjectionInverse;
uniform vec3 upPosition;
uniform vec3 sunPosition;
uniform vec3 cameraPosition;
#if WATER_STYLE == 1 || WATER_STYLE == 2
uniform mat4 gbufferModelViewInverse;
uniform float frameTimeCounter;
#endif

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 sceneOutput;

#ifdef HDR
/*
const int colortex14Format = RGBA8;
const bool colortex14Clear = true;
const vec4 colortex14ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
*/
#endif

const float SKY_DEPTH = 1.0 - 1.0e-6;
const float NUMERIC_EPSILON = 1.0e-6;
const float DEPTH24_TOLERANCE = 4.0 / 16581375.0;

ivec2 MaxScreenPixel() {
    return max(ivec2(int(viewWidth), int(viewHeight)) - ivec2(1), ivec2(0));
}

ivec2 ClampScreenPixel(ivec2 pixel) {
    return clamp(pixel, ivec2(0), MaxScreenPixel());
}

float ReadSurfaceDepth(ivec2 pixel) {
    return texelFetch(depthtex0, ClampScreenPixel(pixel), 0).r;
}

vec3 ReconstructViewPosition(ivec2 pixel, float depth) {
    vec2 uv = (vec2(pixel) + vec2(0.5)) / vec2(viewWidth, viewHeight);
    vec4 clipPosition = vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec4 viewPosition = gbufferProjectionInverse * clipPosition;
    float w = viewPosition.w;
    if (abs(w) < NUMERIC_EPSILON) {
        w = w < 0.0 ? -NUMERIC_EPSILON : NUMERIC_EPSILON;
    }
    return viewPosition.xyz / w;
}

#include "/lib/water/water.glsl"
#include "/lib/common/biome_tint.glsl"
#if WATER_STYLE == 2
#include "/lib/water/water_anime.glsl"
#include "/lib/water/shore_map.glsl"
#elif WATER_STYLE == 1
#include "/lib/water/water_pixel.glsl"
#include "/lib/water/shore_map.glsl"
#endif
#include "/lib/water/water_resolve.glsl"

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    vec3 sceneColor = texelFetch(colortex0, pixel, 0).rgb;
    vec4 descriptor = texelFetch(colortex3, pixel, 0);

    if (isEyeInWater == 1) {
        descriptor = vec4(0.0);
    }

    vec4 overlayMask = texelFetch(colortex2, pixel, 0);
    if (overlayMask.a > 0.80 && overlayMask.a < 0.90) {
        descriptor = vec4(0.0);
    }

    if (HasWaterDescriptor(descriptor)
     && IsWaterSurface(descriptor)
     && WaterDescriptorDepth(descriptor)
        > ReadSurfaceDepth(pixel) + DEPTH24_TOLERANCE) {
        descriptor = vec4(0.0);
    }
    vec3 color = ResolveWater(sceneColor, descriptor, pixel);
    sceneOutput = vec4(color, 1.0);
}
