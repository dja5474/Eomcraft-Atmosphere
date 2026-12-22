#ifndef SHAFT_HISTORY_GLSL
#define SHAFT_HISTORY_GLSL

uniform sampler2D depthtex0;
uniform int frameCounter;
#ifdef SHAFTS_TRANSIENT
layout(rgba16f) uniform writeonly image2D colorimg9;
#else
layout(rgba16f) uniform image2D shaftHistoryImg;
uniform vec3 previousCameraPosition;
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;
#endif

float ShaftDither(float pattern) {
#ifdef SHAFTS_TRANSIENT
    return fract(pattern);
#else
    return fract(pattern + 0.375 * float(frameCounter & 7));
#endif
}

float ShaftSurfaceReach(vec4 view, float depth) {
    if (depth >= 1.0 - 1.0e-6) {
        return SHAFT_REACH;
    }
    return min(length(view.xyz) / max(abs(view.w), 1.0e-6), SHAFT_REACH);
}

#ifdef SHAFTS_FROXELS
float ShaftSurfaceReach(vec2 uv) {
    ivec2 pixel = ivec2(uv * vec2(textureSize(depthtex0, 0)));
    float depth = texelFetch(depthtex0, pixel, 0).r;
    vec4 view = gbufferProjectionInverse * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
    return ShaftSurfaceReach(view, depth);
}
#endif

#ifndef SHAFTS_TRANSIENT
float ShaftHistoryStamp(int frame) {
    return float((frame & 1023) + 1);
}

float ReprojectShaft(ivec2 grid, vec3 anchor, float reach, float lit, float current) {
    vec3 delta = cameraPosition - previousCameraPosition;
    float persistence = 0.72 * smoothstep(0.15, 0.60, ShaftSkyLight());
    if (frameCounter == 0 || dot(delta, delta) > 4.0 || reach <= 2.0 || persistence <= 0.0) {
        return current;
    }
    vec4 previous = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(anchor + delta, 1.0));
    if (previous.w <= 0.0 || any(greaterThanEqual(abs(previous.xy), vec2(previous.w)))) {
        return current;
    }
    vec2 p = (previous.xy / previous.w * 0.5 + 0.5) * vec2(grid) - 0.5;
    ivec2 base = ivec2(floor(p));
    vec2 f = fract(p);
    float inverseTolerance = 1.0 / (0.5 + 0.08 * reach);
    float total = 0.0;
    float history = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 side = ivec2(i & 1, i >> 1);
        ivec2 tap = clamp(base + side, ivec2(0), grid - 1);
        vec4 old = imageLoad(shaftHistoryImg, tap + ShaftHistoryOffset(frameCounter - 1, grid));
        float depthWeight = ShaftDepthWeight((old.g - reach) * inverseTolerance);
        if (old.a != ShaftHistoryStamp(frameCounter - 1) || depthWeight <= 0.0) {
            continue;
        }
        vec2 w = mix(1.0 - f, f, vec2(side));
        float weight = w.x * w.y * depthWeight * (1.0 - smoothstep(0.08, 0.32, abs(old.b - lit)));
        total += weight;
        history += old.r * weight;
    }
    return current + persistence * (history - current * total);
}
#endif

void StoreShaft(ivec2 column, vec3 anchor, float reach, float lit) {
#ifdef SHAFTS_HALF_RES
    float current = lit;
#else
    float current = ShaftBeam(lit, reach);
#endif
#ifdef SHAFTS_TRANSIENT
    if (all(lessThan(column, imageSize(colorimg9)))) {
        imageStore(colorimg9, column, vec4(current, reach, 0.0, 0.0));
    }
#else
    ivec2 grid = ShaftGrid(textureSize(depthtex0, 0));
    float filtered = current;
    if (lit < 0.999) {
        filtered = ReprojectShaft(grid, anchor, reach, lit, current);
    }
    imageStore(shaftHistoryImg, column + ShaftHistoryOffset(frameCounter, grid),
               vec4(filtered, reach, lit, ShaftHistoryStamp(frameCounter)));
#endif
}

#endif
