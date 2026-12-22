#ifndef SAND_GRAINS_GLSL
#define SAND_GRAINS_GLSL

#include "/lib/common/hash.glsl"
#include "/lib/atmosphere/sandstorm.glsl"

const float GRAIN_CELL = 1.5;
const float GRAIN_WRAP = 1536.0;
const float GRAIN_NEAR = 6.0;
const float GRAIN_REACH = 20.0;
const float GRAIN_SPEED = 5.0;
const float GRAIN_SIZE = 1.0 / 16.0;
const float GRAIN_DENSITY = 0.35;
const int GRAIN_STEPS = 14;

struct SandGrain {
    float t;
    float tone;
    float alpha;
};

bool SandGrains(vec3 dir, float reach, float storm, out SandGrain grain) {
    grain = SandGrain(0.0, 1.0, 0.0);
    vec3 eye = gbufferModelViewInverse[3].xyz;
    vec3 forward = -gbufferModelViewInverse[2].xyz;
    float facing = dot(dir, forward);
    float end = min(reach, GRAIN_REACH);
    if (dir.y > 1.0e-4) {
        end = min(end, 3.0 / dir.y);
    } else if (dir.y < -1.0e-4) {
        end = min(end, -2.0 / dir.y);
    }
    if (GRAIN_NEAR >= end || facing < 0.2) {
        return false;
    }
    vec3 right = gbufferModelViewInverse[0].xyz;
    vec3 up = gbufferModelViewInverse[1].xyz;
    vec2 drift = WIND_DIRECTION * (GRAIN_SPEED * frameTimeCounter);
    vec3 shift = vec3(mod(cameraPosition.x, GRAIN_WRAP) - mod(drift.x, GRAIN_WRAP), cameraPosition.y,
                      mod(cameraPosition.z, GRAIN_WRAP) - mod(drift.y, GRAIN_WRAP));
    vec3 start = eye + shift + dir * GRAIN_NEAR;
    vec3 safe = vec3(abs(dir.x) < 1.0e-5 ? 1.0e-5 : dir.x, abs(dir.y) < 1.0e-5 ? 1.0e-5 : dir.y,
                     abs(dir.z) < 1.0e-5 ? 1.0e-5 : dir.z);
    vec3 inv = 1.0 / safe;
    ivec3 cellStep = ivec3(sign(safe));
    vec3 tDelta = GRAIN_CELL * abs(inv);
    ivec3 cell = ivec3(floor(start / GRAIN_CELL));
    vec3 tNext = GRAIN_NEAR + ((vec3(cell) + step(0.0, safe)) * GRAIN_CELL - start) * inv;
    float chance = 256.0 * GRAIN_DENSITY * storm;
    for (int i = 0; i < GRAIN_STEPS; i++) {
        uint h = HashBits(ivec3(cell.x & 1023, cell.y + 4096, cell.z & 1023));
        if (float(h & 255u) < chance) {
            vec3 jitter = vec3(uvec3(h >> 8u, h >> 14u, h >> 20u) & 63u) / 63.0;
            float bob = 0.1 * sin(frameTimeCounter * 3.0 + float(h >> 26u));
            vec3 toGrain = (vec3(cell) + 0.15 + 0.7 * jitter) * GRAIN_CELL + vec3(0.0, bob, 0.0) - shift - eye;
            float depth = dot(toGrain, forward);
            vec3 offset = dir * (depth / facing) - toGrain;
            vec2 local = vec2(dot(offset, right), dot(offset, up));
            float t = depth / facing;
            if (max(abs(local.x), abs(local.y)) < 0.5 * GRAIN_SIZE && t > GRAIN_NEAR && t < end) {
                grain.t = t;
                grain.tone = (h & (1u << 31u)) != 0u ? 1.1 : 1.25;
                grain.alpha = smoothstep(GRAIN_NEAR, GRAIN_NEAR + 2.0, t)
                            * (1.0 - smoothstep(GRAIN_REACH - 6.0, GRAIN_REACH, t)) * smoothstep(3.0, 2.0, toGrain.y);
                return true;
            }
        }
        int axis = tNext.x < tNext.y ? (tNext.x < tNext.z ? 0 : 2) : (tNext.y < tNext.z ? 1 : 2);
        vec3 mask = vec3(equal(ivec3(axis), ivec3(0, 1, 2)));
        if (dot(tNext, mask) > end) {
            break;
        }
        cell += ivec3(mask) * cellStep;
        tNext += mask * tDelta;
    }
    return false;
}

#endif
