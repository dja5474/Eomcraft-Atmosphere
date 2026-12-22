#ifndef KIT_BLOOM_GLSL
#define KIT_BLOOM_GLSL

// Bloom pyramid ported from Glimmer by jbritain under the MIT license, see
// THIRD-PARTY-LICENSES.txt.

#include "/lib/settings.glsl"
#include "/lib/post/kit_settings.glsl"

#ifdef BLOOM
/*
const int colortex1Format = R11F_G11F_B10F;
*/
#endif

const bool colortex1Clear = false;

float RGBToLuminance(vec3 col) {
    return dot(col, vec3(0.2126f, 0.7152f, 0.0722f));
}

float kitKarisWeight(vec3 col) {
    return 1.0 / (1.0 + sqrt(max(RGBToLuminance(col), 0.0)) * 0.25);
}

#ifdef HDR
const float kitGlowSize = float(HDR_GLOW_SIZE);
const float kitGlowNorm = 5.0 / (1.0 + kitGlowSize * (1.0 + kitGlowSize * (1.0 + kitGlowSize * (1.0 + kitGlowSize))));
#endif

vec3 kitBSplineLod(sampler2D sourceTexture, vec2 coord, float lod, vec2 mipSize) {
    vec2 st = coord * mipSize - 0.5;
    vec2 i = floor(st);
    vec2 f = st - i;
    vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
    vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
    vec2 w3 = f * f * f / 6.0;
    vec2 s0 = w0 + w1;
    vec2 s1 = 1.0 - s0;
    vec2 inv = 1.0 / mipSize;
    vec2 t0 = (i - 0.5 + w1 / s0) * inv;
    vec2 t1 = (i + 1.5 + w3 / s1) * inv;
    vec3 low = s0.x * textureLod(sourceTexture, t0, lod).rgb
             + s1.x * textureLod(sourceTexture, vec2(t1.x, t0.y), lod).rgb;
    vec3 high = s0.x * textureLod(sourceTexture, vec2(t0.x, t1.y), lod).rgb
              + s1.x * textureLod(sourceTexture, t1, lod).rgb;
    return s0.y * low + s1.y * high;
}

vec3 kitRadial9Lod(sampler2D sourceTexture, vec2 coord, float lod, vec2 stepUv) {
    vec2 d = stepUv * 0.70710678;
    vec3 c = textureLod(sourceTexture, coord, lod).rgb * 0.24;
    c += (textureLod(sourceTexture, coord + vec2(stepUv.x, 0.0), lod).rgb
        + textureLod(sourceTexture, coord + vec2(-stepUv.x, 0.0), lod).rgb
        + textureLod(sourceTexture, coord + vec2(0.0, stepUv.y), lod).rgb
        + textureLod(sourceTexture, coord + vec2(0.0, -stepUv.y), lod).rgb) * 0.115;
    c += (textureLod(sourceTexture, coord + vec2(d.x, d.y), lod).rgb
        + textureLod(sourceTexture, coord + vec2(-d.x, d.y), lod).rgb
        + textureLod(sourceTexture, coord + vec2(d.x, -d.y), lod).rgb
        + textureLod(sourceTexture, coord + vec2(-d.x, -d.y), lod).rgb) * 0.075;
    return c;
}

vec3 kitBloomCombine(sampler2D sourceTexture, vec2 coord) {
    ivec2 base = textureSize(sourceTexture, 0);
    float r = clamp(float(BLOOM_RADIUS), 0.1, 2.0);
    float rLod = clamp(log2(max(r, 0.5)), -0.5, 1.0);
    vec2 unit = vec2(viewHeight / max(viewWidth, 1.0), 1.0) / float(max(base.y, 1));
    vec3 m0 = textureLod(sourceTexture, coord, max(0.0, 0.5 + 0.5 * rLod)).rgb;
    vec3 m1 = textureLod(sourceTexture, coord, 1.5 + 0.5 * rLod).rgb;
    vec3 m2 = kitBSplineLod(sourceTexture, coord, 2.0, vec2(max(base >> 2, ivec2(1))));
    vec3 m3 = kitBSplineLod(sourceTexture, coord, 3.0, vec2(max(base >> 3, ivec2(1))));
    float lod4 = 4.0 + 0.65 * max(rLod, 0.0);
    vec3 m4 = kitRadial9Lod(sourceTexture, coord, lod4, unit * (0.95 * exp2(lod4)));
#ifdef HDR
    float s = kitGlowSize;
    float s2 = s * s;
    float s3 = s2 * s;
    float s4 = s2 * s2;
    vec3 sum = m0 + m1 * (s * 0.92) + m2 * (s2 * 0.86) + m3 * (s3 * 0.80) + m4 * (s4 * 0.78);
    return sum * (clamp(0.01 * float(BLOOM_STRENGTH), 0.0, 1.0) * 50.0 * kitGlowNorm);
#else
    vec3 sum = m0 + m1 * 0.92 + m2 * 0.86 + m3 * 0.80 + m4 * 0.78;
    return sum * clamp(0.01 * float(BLOOM_STRENGTH), 0.0, 1.0);
#endif
}

vec3 kitSampleBloom(sampler2D sourceTexture, vec2 screenUv) {
    vec2 uv = clamp(screenUv * 0.5, vec2(0.5 / 1024.0, 0.5 / 512.0), vec2(511.5 / 1024.0, 255.5 / 512.0));
    return textureLod(sourceTexture, uv, 0.0).rgb;
}

float kitBloomWhitesFloor = 0.0;

vec3 ExtractBloom(vec3 color) {
    color = max(color, vec3(0.0));
    float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
#ifdef HDR
    float threshold = clamp(float(BLOOM_THRESHOLD) + 0.35, 0.05, 1.35);
#else
    float threshold = clamp(float(BLOOM_THRESHOLD), 0.05, 0.95);
#endif
    float knee = 0.16;
    if (lum <= threshold - knee) {
        return vec3(0.0);
    }
    float soft = lum - threshold + knee;
    soft = clamp(soft, 0.0, 2.0 * knee);
    soft = (soft * soft) / (4.0 * knee + 1.0e-5);
    float weight = max(soft, lum - threshold) / max(lum, 1.0e-5);
    vec3 extracted = max(color * clamp(weight, 0.0, 2.0), vec3(0.0));
    float maxC = max(color.r, max(color.g, color.b));
    float minC = min(color.r, min(color.g, color.b));
    float saturation = (maxC - minC) / max(maxC, 1.0e-5);
    float warmExcess = clamp((min(color.r, color.g) - color.b) / max(maxC, 1.0e-5), 0.0, 1.0);
    float whiteYellowMask = smoothstep(0.018, 0.042, warmExcess) * (1.0 - smoothstep(0.28, 0.42, saturation));
    float whiteKill = smoothstep(0.04, 0.30, saturation);
    float whitesReduction = max(clamp(float(BLOOM_WHITES_REDUCTION), 0.0, 1.0), kitBloomWhitesFloor);
    float whiteCut = 1.0 - whitesReduction * (1.0 - whiteKill) * (1.0 - whiteYellowMask);
    float whiteYellowCut = 1.0 - clamp(float(BLOOM_WHITE_YELLOWS_REDUCTION), 0.0, 1.0) * whiteYellowMask;
    return extracted * whiteCut * whiteYellowCut;
}

vec3 kitInverseToneMap(vec3 color) {
#ifdef HDR
    return color;
#else
    vec3 t = clamp((color - vec3(0.90)) / 0.10, 0.0, 1.0);
    t = t * t * t;
    float gPeak = 1.0 + 47.0 * max(t.r, max(t.g, t.b));
    float maxC = max(color.r, max(color.g, color.b));
    float minC = min(color.r, min(color.g, color.b));
    float chromaGate = smoothstep(0.05, 0.25, (maxC - minC) / max(maxC, 1.0e-5));
    vec3 gain = mix(vec3(gPeak), 1.0 + 47.0 * t, chromaGate);
    return color * gain;
#endif
}

#ifdef KIT_BLOOM_SOURCE_MASK
float kitBloomSkyLuma = -1.0;
#ifdef HDR
bool kitBloomSun = false;
#endif
uniform sampler2D colortex2;
float kitBloomSourceWeight(float mark) {
    if (abs(mark - 0.30) < 0.03) {
        return 0.0;
    }
#ifndef BLOOM_ENTITIES
#ifdef HDR
    bool glowItem = abs(mark - 116.0 / 255.0) < 0.5 / 255.0;
#else
    bool glowItem = false;
#endif
    if (abs(mark - 0.45) < 0.02 && !glowItem) {
        return 0.0;
    }
#endif
    return 1.0;
}
vec3 kitBloomAboveSky(vec3 color) {
    if (kitBloomSkyLuma < 0.0) {
        return color;
    }
    float share = (RGBToLuminance(color) - kitBloomSkyLuma) / max(1.0 - kitBloomSkyLuma, 0.05);
    return color * clamp(share, 0.0, 1.0);
}
vec3 kitBloomTapPixel(sampler2D sourceTexture, ivec2 pixel) {
    vec3 color = kitBloomAboveSky(texelFetch(sourceTexture, pixel, 0).rgb);
#ifdef HDR
    if (kitBloomSun) {
        return max(color - vec3(1.0), vec3(0.0)) * 0.20;
    }
#endif
    float mark = texelFetch(colortex2, pixel, 0).a;
#ifdef HDR
    if (abs(mark - 64.0 / 255.0) < 0.5 / 255.0) {
        return ExtractBloom(color * float(HDR_EMISSIVE)) * 0.25;
    }
    if (abs(mark - 164.0 / 255.0) < 0.5 / 255.0 || abs(mark - 190.0 / 255.0) < 0.5 / 255.0) {
        return color * 0.35;
    }
#endif
    return ExtractBloom(kitInverseToneMap(color)) * kitBloomSourceWeight(mark);
}
#else
vec3 kitBloomTapPixel(sampler2D sourceTexture, ivec2 pixel) {
    return ExtractBloom(kitInverseToneMap(texelFetch(sourceTexture, pixel, 0).rgb));
}
#endif

vec3 kitBrightExtract(sampler2D sourceTexture, vec2 screenUv) {
    ivec2 maxPixel = max(ivec2(int(viewWidth), int(viewHeight)) - ivec2(1), ivec2(0));
    ivec2 base = clamp(ivec2(floor(screenUv * vec2(viewWidth, viewHeight) - 0.5)),
                       ivec2(0), max(maxPixel - ivec2(1), ivec2(0)));
    ivec2 p1 = min(base + ivec2(1, 0), maxPixel);
    ivec2 p2 = min(base + ivec2(0, 1), maxPixel);
    ivec2 p3 = min(base + ivec2(1, 1), maxPixel);
    vec3 c0 = kitBloomTapPixel(sourceTexture, base);
    vec3 c1 = kitBloomTapPixel(sourceTexture, p1);
    vec3 c2 = kitBloomTapPixel(sourceTexture, p2);
    vec3 c3 = kitBloomTapPixel(sourceTexture, p3);
    vec3 sum = c0 * kitKarisWeight(c0) + c1 * kitKarisWeight(c1)
             + c2 * kitKarisWeight(c2) + c3 * kitKarisWeight(c3);
    return sum * 0.25;
}

#endif
