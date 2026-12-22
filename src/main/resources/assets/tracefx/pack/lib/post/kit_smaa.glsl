#ifndef KIT_SMAA_GLSL
#define KIT_SMAA_GLSL

// SMAA by Jimenez and others, ported from Mellow by TheCMK under the Apache 2.0 license, see
// THIRD-PARTY-LICENSES.txt.

#include "/lib/post/kit_settings.glsl"

uniform vec2 resolution;
uniform vec2 resolutionInv;

uniform sampler2D colortex2;

uniform sampler2D smaaAreaTex;
uniform sampler2D smaaSearchTex;

float redmeanSq(vec3 a, vec3 b) {
    float r = step(0.5, 0.5 * (a.r + b.r));
    vec3 d = a - b;
    return dot(d * d, vec3(2.0 + r, 4.0, 3.0 - r));
}

float redmean(vec3 a, vec3 b) {
    return sqrt(redmeanSq(a, b));
}

float fma(float a, float b, float c) {
    return a * b + c;
}

vec2 fma(vec2 a, vec2 b, vec2 c) {
    return a * b + c;
}

vec4 fma(vec4 a, vec4 b, vec4 c) {
    return a * b + c;
}

float search_length(vec2 Sample, const float Offset) {
    const vec2 SEARCH_TEX_SIZE = vec2(66, 33);

    vec2 Scale = SEARCH_TEX_SIZE * vec2(0.5, -1.0) + vec2(-1, 1);
    vec2 Bias = SEARCH_TEX_SIZE * vec2(Offset, 1) + vec2(0.5, -0.5);

    Scale /= vec2(64, 16);
    Bias /= vec2(64, 16);

    return textureLod(smaaSearchTex, Sample * Scale + Bias, 0.0).r;
}

float SMAASearchXLeft(vec2 texcoord, float end) {
    vec2 e = vec2(0.0, 1.0);
    while (texcoord.x > end &&
           e.g > 0.8281 &&
           e.r == 0.0) {
        e = textureLod(colortex2, texcoord, 0.0).rg;
        texcoord = fma(-vec2(2.0, 0.0), resolutionInv.xy, texcoord);
    }

    float offset = fma(-(255.0 / 127.0), search_length(e, 0.0), 3.25);
    return fma(resolutionInv.x, offset, texcoord.x);
}

float SMAASearchXRight(vec2 texcoord, float end) {
    vec2 e = vec2(0.0, 1.0);
    while (texcoord.x < end &&
           e.g > 0.8281 &&
           e.r == 0.0) {
        e = textureLod(colortex2, texcoord, 0.0).rg;
        texcoord = fma(vec2(2.0, 0.0), resolutionInv.xy, texcoord);
    }
    float offset = fma(-(255.0 / 127.0), search_length(e, 0.5), 3.25);
    return fma(-resolutionInv.x, offset, texcoord.x);
}

float SMAASearchYUp(vec2 texcoord, float end) {
    vec2 e = vec2(1.0, 0.0);
    while (texcoord.y > end &&
           e.r > 0.8281 &&
           e.g == 0.0) {
        e = textureLod(colortex2, texcoord, 0.0).rg;
        texcoord = fma(-vec2(0.0, 2.0), resolutionInv.xy, texcoord);
    }
    float offset = fma(-(255.0 / 127.0), search_length(e.gr, 0.0), 3.25);
    return fma(resolutionInv.y, offset, texcoord.y);
}

float SMAASearchYDown(vec2 texcoord, float end) {
    vec2 e = vec2(1.0, 0.0);
    while (texcoord.y < end &&
           e.r > 0.8281 &&
           e.g == 0.0) {
        e = textureLod(colortex2, texcoord, 0.0).rg;
        texcoord = fma(vec2(0.0, 2.0), resolutionInv.xy, texcoord);
    }
    float offset = fma(-(255.0 / 127.0), search_length(e.gr, 0.5), 3.25);
    return fma(-resolutionInv.y, offset, texcoord.y);
}

vec2 sample_area(float d1, float d2, float e1, float e2) {
    vec2 Coord = 16.0 * round(4.0 * vec2(e1, e2)) + vec2(d1, d2) + 0.5;
    return textureLod(smaaAreaTex, Coord / vec2(160.0, 560.0), 0.0).rg;
}

#endif
