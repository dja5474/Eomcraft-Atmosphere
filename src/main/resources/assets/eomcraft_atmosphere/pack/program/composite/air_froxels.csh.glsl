#include "/lib/settings.glsl"

layout(local_size_x = 16, local_size_y = 2, local_size_z = 1) in;
#ifdef SHAFTS_FROXELS
const ivec3 workGroups = ivec3(12, 54, 1);
#else
const ivec3 workGroups = ivec3(10, 45, 1);
#endif

layout(rgba16f) uniform image3D airFroxelImg;

uniform int isEyeInWater;
#include "/lib/common/world_time.glsl"
uniform float frameTimeCounter;
uniform float thunderStrength;
uniform ivec2 eyeBrightnessSmooth;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform vec3 skyColor;
uniform vec3 fogColor;
#ifndef SHADOWS
uniform vec3 cameraPosition;
uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform vec3 upPosition;
uniform float rainStrength;
#endif
#include "/lib/common/biome_tint.glsl"

#include "/lib/lighting/shadows.glsl"
#include "/lib/common/overworld.glsl"
#include "/lib/water/water.glsl"
#include "/lib/atmosphere/sky.glsl"
#ifdef FLOOD_ACTIVE
uniform sampler3D rcFloodSampler;
#endif
#include "/lib/atmosphere/air.glsl"
#include "/lib/atmosphere/air_froxels.glsl"
#ifdef SHAFTS_FROXELS
#include "/lib/atmosphere/shaft_history.glsl"
#endif

float FroxelNoise(ivec2 p) {
    return fract(52.9829189 * fract(dot(vec2(p), vec2(0.06711056, 0.00583715))));
}

void main() {
    if (!(IsOverworldSky() || IsNether()) || isEyeInWater == 1 || isEyeInWater == 2) {
        return;
    }
    ivec2 column = ivec2(gl_GlobalInvocationID.xy);
    vec2 uv = (vec2(column) + 0.5) / vec2(AIR_FROXEL_X, AIR_FROXEL_Y);
    vec4 view = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, 1.0, 1.0);
    vec3 dir = normalize(mat3(gbufferModelViewInverse) * (view.xyz / view.w));
    vec3 eye = gbufferModelViewInverse[3].xyz;
    float dither = FroxelNoise(column);
    AirRay ray = AirRaySetup(eye, dir);

    vec3 scattered = vec3(0.0);
    float passed = 1.0;
#ifdef SHAFTS_FROXELS
    float reach = any(greaterThan(ray.shaftColor, vec3(0.0))) ? ShaftSurfaceReach(uv) : 0.0;
    ray.shaftReach = reach;
    ray.shadowDither = reach > 2.0 ? ShaftDither(dither) : dither;
    float litLength = 0.0;
    float litMoment = 0.0;
#endif
    for (int k = 0; k < AIR_FROXEL_Z; k++) {
        float t0 = AirFroxelEdge(float(k));
        float t1 = AirFroxelEdge(float(k + 1));
        float visibility;
        vec4 air = AirSegment(ray, eye, dir, t0, t1, dither, visibility);
        float transmittance = exp(-air.a);
        scattered += passed * (air.a > 1.0e-6 ? air.rgb * (1.0 - transmittance) : vec3(0.0));
        passed *= transmittance;
#ifdef SHAFTS_FROXELS
        float end = min(t1, reach);
        float span = max(end - t0, 0.0) * visibility;
        litLength += span;
        litMoment += span * (t0 + end) * 0.5;
#endif
        imageStore(airFroxelImg, ivec3(column, k), vec4(scattered, max(passed, 1.0 / 1024.0)));
    }
#ifdef SHAFTS_FROXELS
    float anchor = litLength > 1.0e-4 ? litMoment / litLength : reach * 0.5;
    float lit = clamp(litLength / max(reach, 1.0e-4), 0.0, 1.0);
    StoreShaft(column, eye + dir * anchor, reach, lit);
#endif
}
