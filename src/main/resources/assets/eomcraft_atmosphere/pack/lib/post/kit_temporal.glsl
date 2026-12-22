#ifndef KIT_TEMPORAL_GLSL
#define KIT_TEMPORAL_GLSL

uniform sampler2D colortex12;
uniform sampler2D depthtex0;
#ifndef VIEW_SIZE_UNIFORMS
#define VIEW_SIZE_UNIFORMS
uniform float viewWidth;
uniform float viewHeight;
#endif
uniform mat4 gbufferProjectionInverse;

flat in mat4 temporalPrevFromView;
flat in float temporalActive;

const float TEMPORAL_HISTORY_WEIGHT = 0.8;
const float TEMPORAL_EDGE_WEIGHTS = 0.01;
const float TEMPORAL_CLIP_WIDTH = 1.0;
const float TEMPORAL_MOTION_FULL = 0.25;
const float TEMPORAL_MOTION_NONE = 1.5;
const float TEMPORAL_HAND_DEPTH = 0.56;
const float TEMPORAL_SKY_DEPTH = 1.0 - 1.0e-6;

vec3 TemporalYCoCg(vec3 rgb) {
    return vec3(dot(rgb, vec3(0.25, 0.5, 0.25)), dot(rgb, vec3(0.5, 0.0, -0.5)), dot(rgb, vec3(-0.25, 0.5, -0.25)));
}

vec3 TemporalRgb(vec3 ycocg) {
    return vec3(ycocg.x + ycocg.y - ycocg.z, ycocg.x + ycocg.z, ycocg.x - ycocg.y - ycocg.z);
}

vec2 TemporalPreviousUv(vec2 uv, float depth) {
    if (depth < TEMPORAL_HAND_DEPTH) {
        return vec2(-1.0);
    }
    vec4 view = gbufferProjectionInverse * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
    vec3 viewPosition = view.xyz / view.w;
    vec4 previous = temporalPrevFromView * vec4(viewPosition, depth >= TEMPORAL_SKY_DEPTH ? 0.0 : 1.0);
    return previous.w > 0.0 ? previous.xy / previous.w * 0.5 + 0.5 : vec2(-1.0);
}

vec4 TemporalHistory(vec2 uv, vec2 size, vec2 invSize) {
    vec2 position = uv * size;
    vec2 center = floor(position - 0.5) + 0.5;
    vec2 f = position - center;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    vec2 w3 = f * f * (-0.5 + 0.5 * f);
    vec2 w12 = w1 + w2;
    vec2 p0 = (center - 1.0) * invSize;
    vec2 p3 = (center + 2.0) * invSize;
    vec2 p12 = (center + w2 / w12) * invSize;
    vec4 sum = textureLod(colortex12, vec2(p12.x, p0.y), 0.0) * (w12.x * w0.y)
             + textureLod(colortex12, vec2(p0.x, p12.y), 0.0) * (w0.x * w12.y)
             + textureLod(colortex12, p12, 0.0) * (w12.x * w12.y)
             + textureLod(colortex12, vec2(p3.x, p12.y), 0.0) * (w3.x * w12.y)
             + textureLod(colortex12, vec2(p12.x, p3.y), 0.0) * (w12.x * w3.y);
    float total = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    return sum / total;
}

vec3 TemporalClip(vec3 history, vec3 low, vec3 high) {
    vec3 center = 0.5 * (low + high);
    vec3 offset = history - center;
    vec3 units = abs(offset) / max(0.5 * (high - low), vec3(1.0e-4));
    float strongest = max(units.x, max(units.y, units.z));
    return strongest > 1.0 ? center + offset / strongest : history;
}

vec3 TemporalResolve(sampler2D scene, ivec2 pixel, vec2 uv, vec3 current, float edgeWeights) {
    if (edgeWeights <= TEMPORAL_EDGE_WEIGHTS || temporalActive < 0.5) {
        return current;
    }
    vec2 previousUv = TemporalPreviousUv(uv, texelFetch(depthtex0, pixel, 0).r);
    if (any(lessThan(previousUv, vec2(0.0))) || any(greaterThan(previousUv, vec2(1.0)))) {
        return current;
    }
    vec2 size = vec2(viewWidth, viewHeight);
    vec2 deltaPx = (previousUv - uv) * size;
    float motionSq = dot(deltaPx, deltaPx);
    if (motionSq >= TEMPORAL_MOTION_NONE * TEMPORAL_MOTION_NONE) {
        return current;
    }
    float motion = sqrt(motionSq);
    float weight = TEMPORAL_HISTORY_WEIGHT * (1.0 - smoothstep(TEMPORAL_MOTION_FULL, TEMPORAL_MOTION_NONE, motion));
    vec4 history = motionSq < 1.0e-6 ? texelFetch(colortex12, pixel, 0) : TemporalHistory(previousUv, size, 1.0 / size);
    if (abs(history.a - 1.0) > 0.01) {
        return current;
    }
    ivec2 last = ivec2(size) - 1;
    vec3 sum = vec3(0.0);
    vec3 squares = vec3(0.0);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec3 tap = TemporalYCoCg(texelFetch(scene, clamp(pixel + ivec2(x, y), ivec2(0), last), 0).rgb);
            sum += tap;
            squares += tap * tap;
        }
    }
    vec3 mean = sum * (1.0 / 9.0);
    vec3 deviation = sqrt(max(squares * (1.0 / 9.0) - mean * mean, 0.0));
    vec3 currentYCoCg = TemporalYCoCg(current);
    vec3 low = min(mean - deviation * TEMPORAL_CLIP_WIDTH, currentYCoCg);
    vec3 high = max(mean + deviation * TEMPORAL_CLIP_WIDTH, currentYCoCg);
    vec3 clipped = TemporalRgb(TemporalClip(TemporalYCoCg(max(history.rgb, 0.0)), low, high));
    return mix(current, max(clipped, 0.0), weight);
}

#endif
