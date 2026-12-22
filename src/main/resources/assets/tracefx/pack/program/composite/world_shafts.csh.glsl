#include "/lib/settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const vec2 workGroupsRender = vec2(0.5, 0.5);

#ifdef SHAFTS_HALF_RES
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;

#include "/lib/atmosphere/sandstorm.glsl"
#include "/lib/lighting/shadows.glsl"
#include "/lib/atmosphere/world_shafts.glsl"
#include "/lib/atmosphere/shaft_history.glsl"

float ShaftJitter(ivec2 cell) {
    vec2 quad = vec2(cell >> 1);
    float seed = fract(52.9829189 * fract(dot(quad, vec2(0.06711056, 0.00583715))));
    int lane = (cell.x & 1) + 2 * (cell.y & 1);
    return ShaftDither(seed + 0.25 * float(lane));
}

vec2 ShaftProbe(vec3 start, vec3 span, float t) {
    float visibility = ShadowAirVisibility(start + span * t);
    return vec2(visibility, visibility * t);
}

vec2 TraceShaft(vec3 start, vec3 span, float reach, float jitter) {
    bool longRay = reach > 24.0;
    float stride = longRay ? 1.0 / 12.0 : 1.0 / 8.0;
    float first = (longRay || jitter < 0.5) ? 1.0 : 0.0;
    vec2 sum = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        float t = float(i) * 0.25 + (first + jitter) * stride;
        sum += ShaftProbe(start, span, t);
    }
    if (sum.x > 3.99) {
        return vec2(1.0, 0.5);
    }
    for (int i = 0; i < 4; i++) {
        float t = float(i) * 0.25 + (1.0 - first + jitter) * stride;
        sum += ShaftProbe(start, span, t);
        if (longRay) {
            sum += ShaftProbe(start, span, t + 2.0 * stride);
        }
    }
    float center = sum.x > 1.0e-4 ? sum.y / sum.x : 0.5;
    return vec2(sum.x * stride, center);
}
#endif

void main() {
#ifdef SHAFTS_HALF_RES
    ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
    ivec2 screen = textureSize(depthtex0, 0);
    ivec2 grid = ShaftGrid(screen);
    if (any(greaterThanEqual(cell, grid)) || ShaftLightShare(SunPathLight()) <= 0.0) {
        return;
    }
    vec2 uv = (vec2(cell) + 0.5) / vec2(grid);
    float depth = texelFetch(depthtex0, min(cell * 2 + 1, screen - 1), 0).r;
    vec4 view = gbufferProjectionInverse * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
    vec3 dir = normalize(mat3(gbufferModelViewInverse) * view.xyz);
    float reach = ShaftSurfaceReach(view, depth);
    if (reach <= 2.0 || dir.y <= -0.65) {
        StoreShaft(cell, vec3(0.0), 0.0, 0.0);
        return;
    }
    vec3 eye = gbufferModelViewInverse[3].xyz;
    vec3 start = ShadowClip(eye);
    vec3 span = ShadowClip(eye + dir * reach) - start;
    vec2 ray = TraceShaft(start, span, reach, ShaftJitter(cell));
    StoreShaft(cell, eye + dir * (reach * ray.y), reach, ray.x);
#endif
}
