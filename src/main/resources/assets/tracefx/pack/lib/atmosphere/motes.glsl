#ifndef MOTES_GLSL
#define MOTES_GLSL

#include "/lib/common/hash.glsl"

const int MOTE_STEPS = 16;
const float MOTE_NEAR = 1.0;
const float MOTE_REACH = 22.0;

const float MOTE_POLLEN = 0.0;
const float MOTE_PETAL = 1.0;
const float MOTE_FIREFLY = 2.0;
const float MOTE_END = 3.0;
const float MOTE_CAVE = 4.0;

uniform sampler2D motesSheet;

struct MoteLook {
    float cell;
    float density;
    vec3 drift;
    float low;
    float high;
    float sprite;
    float wander;
    float lift;
    float frameRate;
    float ceiling;
};

struct Mote {
    float tone;
    float variation;
    vec3 worldPos;
};

#ifdef RC
uniform sampler3D rcOccupancySampler;

float MoteHeightAboveGround(vec3 playerPos) {
    vec3 local = playerPos + fract(cameraPosition) + 64.0;
    ivec3 v = ivec3(floor(local));
    if (any(lessThan(v, ivec3(0, 6, 0))) || any(greaterThanEqual(v, ivec3(128)))) {
        return -1.0;
    }
    for (int k = 0; k <= 6; k++) {
        if (texelFetch(rcOccupancySampler, v - ivec3(0, k, 0), 0).r > 0.45) {
            return k == 0 ? -1.0 : local.y - float(v.y - k + 1);
        }
    }
    return -1.0;
}
#elif GROUND_MAP_ACTIVE == 1
#include "/lib/atmosphere/ground_map.glsl"

float MoteHeightAboveGround(vec3 playerPos) {
    vec3 local = playerPos + fract(cameraPosition) + 64.0;
    float height = local.y - GroundMapTop(local.xz);
    return height > 0.0 && height <= 7.0 ? height : -1.0;
}
#endif

bool MoteInBand(vec3 anchor, float height, MoteLook look, float phase) {
#if defined RC || GROUND_MAP_ACTIVE == 1
    if (look.ceiling > 0.0) {
        float ground = MoteHeightAboveGround(anchor - cameraPosition);
        return ground > look.lift + 0.1 && ground < look.ceiling * (0.6 + 0.4 * fract(phase * 5.3));
    }
#endif
    return height > look.low && height < look.high;
}

int MoteFrame(MoteLook look, float time, float phase) {
    float cycle = fract(time * look.frameRate + phase);
    if (look.sprite != MOTE_FIREFLY) {
        return int(cycle * 4.0);
    }
    return cycle < 0.5 ? 3 : (cycle < 0.6 ? 2 : (cycle < 0.7 ? 0 : (cycle < 0.8 ? 1 : (cycle < 0.9 ? 0 : 2))));
}

float MoteSprite(vec3 dir, vec3 toSpeck, int frame, float row, float along, out float tone) {
    tone = 0.0;
    float dist = length(toSpeck);
    vec3 n = toSpeck / dist;
    float facing = dot(dir, n);
    if (facing < 0.2) {
        return 0.0;
    }
    vec3 local = dir * (dist / facing) - toSpeck;
    vec3 right = abs(n.y) > 0.99 ? vec3(1.0, 0.0, 0.0) : normalize(cross(n, vec3(0.0, 1.0, 0.0)));
    vec3 up = cross(right, n);
    ivec2 texel = ivec2(floor(vec2(dot(local, right), dot(local, up)) * 16.0 + 4.0));
    if (any(lessThan(texel, ivec2(0))) || any(greaterThan(texel, ivec2(7)))) {
        return 0.0;
    }
    if (row != MOTE_CAVE && Bayer4(texel) > 1.0 - smoothstep(MOTE_REACH * 0.6, MOTE_REACH, along)) {
        return 0.0;
    }
    vec4 sprite = texelFetch(motesSheet, ivec2(frame * 8 + texel.x, int(row) * 8 + 7 - texel.y), 0);
    tone = sprite.r;
    return sprite.a > 0.5 ? 1.0 : 0.0;
}

float Motes(vec3 dir, float surfaceDistance, MoteLook look, out Mote mote) {
    mote = Mote(0.0, 0.0, vec3(0.0));
    vec3 eye = gbufferModelViewInverse[3].xyz;
    vec3 origin = eye + cameraPosition - look.drift;
    vec3 safeDir = vec3(abs(dir.x) < 1.0e-5 ? 1.0e-5 : dir.x,
                        abs(dir.y) < 1.0e-5 ? 1.0e-5 : dir.y,
                        abs(dir.z) < 1.0e-5 ? 1.0e-5 : dir.z);
    vec3 invDir = 1.0 / safeDir;
    vec3 stepPositive = step(0.0, safeDir);
    ivec3 cellStep = ivec3(sign(safeDir));
    vec3 tDelta = look.cell * abs(invDir);
    float tMax = min(surfaceDistance, MOTE_REACH);
    ivec3 cell = ivec3(floor((origin + dir * MOTE_NEAR) / look.cell));
    vec3 tNext = ((vec3(cell) + stepPositive) * look.cell - origin) * invDir;
    float nearest = 1.0e9;
    float time = frameTimeCounter;
    for (int i = 0; i < MOTE_STEPS; i++) {
        uint h = HashBits(cell);
        if (float(h & 255u) / 255.0 < look.density) {
            vec3 jitter = vec3(uvec3(h >> 8u, h >> 14u, h >> 20u) & 63u) / 63.0;
            float phase = float((h >> 26u) & 63u) / 63.0;
            float turn = time * 0.699834 + phase * 6.2832;
            vec3 sway = vec3(sin(turn) * look.wander, sin(time * 0.523599 + phase * 9.0) * look.lift,
                             cos(turn * 0.75) * look.wander);
            vec3 anchor = (vec3(cell) + 0.1 + 0.8 * jitter) * look.cell + look.drift;
            vec3 speck = anchor + sway;
            vec3 toSpeck = speck - (eye + cameraPosition);
            float along = dot(toSpeck, dir);
            float height = speck.y - (eye.y + cameraPosition.y);
            if (along > 0.5 && along < surfaceDistance && along < nearest) {
                float tone;
                if (MoteSprite(dir, toSpeck, MoteFrame(look, time, phase), look.sprite, along, tone) > 0.0
                    && MoteInBand(anchor, height, look, phase)) {
                    nearest = along;
                    mote = Mote(tone, phase, speck);
                }
            }
        }
        int axis = tNext.x < tNext.y ? (tNext.x < tNext.z ? 0 : 2) : (tNext.y < tNext.z ? 1 : 2);
        vec3 mask = vec3(equal(ivec3(axis), ivec3(0, 1, 2)));
        if (dot(tNext, mask) > min(tMax, nearest + look.cell)) {
            break;
        }
        cell += ivec3(mask) * cellStep;
        tNext += mask * tDelta;
    }
    return nearest < 1.0e8 ? 1.0 : 0.0;
}

#endif
