#ifndef RIM_LIGHT_GLSL
#define RIM_LIGHT_GLSL

#include "/lib/common/overworld.glsl"

float RimDepth(ivec2 tap, bool glassy) {
    return glassy ? texelFetch(depthtex0, tap, 0).r : texelFetch(depthtex1, tap, 0).r;
}

vec3 ApplyRimLight(vec3 color, ivec2 pixel, inout EdgeCenter c) {
#if RIM_LIGHT > 0
    if (isEyeInWater == 1 || IsNether()) {
        return color;
    }
    vec4 mask = c.mask;
    bool glassy = IsOutlinableTranslucentMask(mask);
    float depth = glassy ? c.topDepth : c.opaqueDepth;
    if (depth >= SKY_DEPTH || depth < 0.56) {
        return color;
    }
    if (IsTranslucentMask(mask) || IsOverlayMask(mask) || IsParticleMask(mask) || IsUnoutlinedMask(mask)
        || IsForeignSurface(mask, c.topDepth)) {
        return color;
    }
    float foliage = MatchesFoliageMask(mask, depth) ? float(RIM_LIGHT_FOLIAGE) * 0.01 : 1.0;
    if (foliage <= 0.0) {
        return color;
    }
    MeasureEdgeCenter(c, pixel, depth);
    float centerDistance = c.distance;

    float scale = c.scaledRadius / max(float(OUTLINE_THICKNESS), 1.0e-3);
    float width = max(1.0, float(RIM_LIGHT_WIDTH) * viewHeight / 1080.0 * min(scale, 1.0));
    float threshold = centerDistance * 1.12 + 0.6;
    float fartherDepth = min((1.0 - gbufferProjection[2][2] - abs(gbufferProjection[3][2]) / threshold) * 0.5, SKY_DEPTH);

    const vec2 directions[8] = vec2[8](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
                                       vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071),
                                       vec2(0.7071, -0.7071), vec2(-0.7071, -0.7071));
    float outer = 0.0;
    float outerAxes = 0.0;
    for (int i = 0; i < 8; i++) {
        ivec2 tap = ClampScreenPixel(pixel + ivec2(round(directions[i] * width)));
        float farther = step(fartherDepth, RimDepth(tap, glassy));
        outer = max(outer, farther);
        if (i == 3) {
            outerAxes = outer;
        }
    }
    if (outer <= 0.0) {
        return color;
    }
    float inner = outerAxes;
    float innerWidth = max(1.0, round(width * 0.5));
    if (innerWidth != round(width)) {
        inner = 0.0;
        for (int i = 0; i < 4; i++) {
            ivec2 tap = ClampScreenPixel(pixel + ivec2(directions[i] * innerWidth));
            inner = max(inner, step(fartherDepth, RimDepth(tap, glassy)));
        }
    }
    FadeEdgeCenter(c, pixel);
    float exposure = c.distanceFade * c.apparentFade * c.atmosphere;
    if (exposure <= 0.0) {
        return color;
    }
    float edge = max(inner, 0.55 * outer);

    float peak = max(color.r, max(color.g, color.b));
    vec3 pale = mix(color, vec3(peak), 0.15);
    float amount = float(RIM_LIGHT) * 0.01 * exposure * edge * foliage;
    return color + pale * (amount * 1.4);
#else
    return color;
#endif
}

vec3 ApplyEdges(vec3 sceneColor, ivec2 pixel) {
    EdgeCenter c = ReadEdgeCenter(pixel);
    vec3 color = ApplyOutline(sceneColor, pixel, c);
    return ApplyRimLight(color, pixel, c);
}

#endif
