#include "/lib/settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const ivec3 workGroups = ivec3(4, 4, 10);

#ifdef OVERLAY_PASS
layout(rg16f) uniform image2D colorimg11;

uniform sampler2D depthtex0;
uniform float viewWidth;
uniform float viewHeight;
uniform float frameTimeCounter;
uniform int isEyeInWater;
uniform vec3 cameraPosition;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
#ifdef MOTES_COMPUTE
uniform float rainStrength;
uniform ivec2 eyeBrightnessSmooth;
uniform vec3 sunPosition;
uniform vec3 upPosition;
#endif

#include "/lib/common/biome_tint.glsl"
#include "/lib/common/overworld.glsl"
#include "/lib/atmosphere/sandstorm.glsl"
#ifdef STORM_PASS
#include "/lib/atmosphere/sand_grains.glsl"
#endif
#ifdef MOTES_COMPUTE
#include "/lib/atmosphere/motes_gate.glsl"
#include "/lib/atmosphere/motes.glsl"

void StampMoteKind(int kind, MoteLook look, ivec3 id, vec2 size) {
    vec3 eye = gbufferModelViewInverse[3].xyz;
    vec3 origin = eye + cameraPosition - look.drift;
    ivec3 baseCell = ivec3(floor(origin / look.cell));
    ivec3 cell = baseCell + ivec3(id.x - 16, id.z - 5, id.y - 16);
    uint h = HashBits(cell);
    if (float(h & 255u) / 255.0 >= look.density) {
        return;
    }
    vec3 jitter = vec3(uvec3(h >> 8u, h >> 14u, h >> 20u) & 63u) / 63.0;
    float phase = float((h >> 26u) & 63u) / 63.0;
    float time = frameTimeCounter;
    float turn = time * 0.699834 + phase * 6.2832;
    vec3 sway = vec3(sin(turn) * look.wander, sin(time * 0.523599 + phase * 9.0) * look.lift,
                     cos(turn * 0.75) * look.wander);
    vec3 anchor = (vec3(cell) + 0.1 + 0.8 * jitter) * look.cell + look.drift;
    vec3 speck = anchor + sway;
    vec3 toSpeck = speck - (eye + cameraPosition);
    float dist = length(toSpeck);
    float depth = dot(toSpeck, -gbufferModelViewInverse[2].xyz);
    if (depth < 0.5 || dist < MOTE_NEAR || dist >= MOTE_REACH) {
        return;
    }
    float height = speck.y - (eye.y + cameraPosition.y);
    if (!MoteInBand(anchor, height, look, phase)) {
        return;
    }
    vec4 clip = gbufferProjection * vec4(dot(toSpeck, gbufferModelViewInverse[0].xyz),
                                         dot(toSpeck, gbufferModelViewInverse[1].xyz), -depth, 1.0);
    vec2 spot = (clip.xy / clip.w * 0.5 + 0.5) * size;
    vec2 pxPerTexel = (0.5 / 16.0) / depth * vec2(gbufferProjection[0][0], gbufferProjection[1][1]) * size;
    float halfTex = (kind == 1 || kind == 4) ? 1.15 : (kind == 3 ? 3.15 : 2.15);
    vec2 extent = pxPerTexel * halfTex + 0.75;
    if (spot.x + extent.x < 0.0 || spot.x - extent.x >= size.x
        || spot.y + extent.y < 0.0 || spot.y - extent.y >= size.y) {
        return;
    }
    ivec2 low = max(ivec2(floor(spot - extent)), ivec2(0));
    ivec2 high = min(min(ivec2(ceil(spot + extent)), ivec2(size) - 1), low + 15);
    int frameX = MoteFrame(look, time, phase) * 8;
    int rowY = int(look.sprite) * 8 + 7;
    int packedKind = (kind == 2 && phase >= 0.5) ? 5 : kind;
    vec2 invPxPerTexel = 1.0 / max(pxPerTexel, vec2(1.0e-4));
    float fadeThreshold = 1.0 - smoothstep(MOTE_REACH * 0.6, MOTE_REACH, dist);
    float proj22 = gbufferProjection[2][2];
    float proj32 = gbufferProjection[3][2];
    for (int y = low.y; y <= high.y; y++) {
        for (int x = low.x; x <= high.x; x++) {
            ivec2 pixel = ivec2(x, y);
            ivec2 texel = ivec2(floor((vec2(pixel) + 0.5 - spot) * invPxPerTexel + 4.0));
            if (any(lessThan(texel, ivec2(0))) || any(greaterThan(texel, ivec2(7)))) {
                continue;
            }
            if (kind != 4 && Bayer4(texel) > fadeThreshold) {
                continue;
            }
            vec4 sprite = texelFetch(motesSheet, ivec2(frameX + texel.x, rowY - texel.y), 0);
            if (sprite.a <= 0.5) {
                continue;
            }
            float surface = texelFetch(depthtex0, pixel, 0).r;
            if (surface < 0.56) {
                continue;
            }
            if (surface < 1.0 - 1.0e-6) {
                float surfaceZ = proj32 / (surface * 2.0 - 1.0 + proj22);
                if (surfaceZ <= depth) {
                    continue;
                }
            }
            float nearer = imageLoad(colorimg11, pixel).x;
            if (nearer > 0.0 && nearer <= dist) {
                continue;
            }
            float code = -(1.0 + float(packedKind) * 2.0 + clamp(sprite.r, 0.0, 0.999));
            imageStore(colorimg11, pixel, vec4(dist, code, 0.0, 0.0));
        }
    }
}
#endif
#endif

void main() {
#ifdef OVERLAY_PASS
    ivec3 id = ivec3(gl_GlobalInvocationID);
    vec2 size = vec2(viewWidth, viewHeight);
#ifdef STORM_PASS
    float storm = StormAmount();
    if (storm > 0.0 && id.z < 5 && IsOverworldSky() && isEyeInWater == 0) {
        vec3 eye = gbufferModelViewInverse[3].xyz;
        vec2 drift = WIND_DIRECTION * (GRAIN_SPEED * frameTimeCounter);
        vec3 shift = vec3(mod(cameraPosition.x, GRAIN_WRAP) - mod(drift.x, GRAIN_WRAP), cameraPosition.y,
                          mod(cameraPosition.z, GRAIN_WRAP) - mod(drift.y, GRAIN_WRAP));
        ivec3 cell = ivec3(floor((eye + shift) / GRAIN_CELL)) + ivec3(id.x - 16, id.z - 2, id.y - 16);
        uint h = HashBits(ivec3(cell.x & 1023, cell.y + 4096, cell.z & 1023));
        if (float(h & 255u) < 256.0 * GRAIN_DENSITY * storm) {
            vec3 jitter = vec3(uvec3(h >> 8u, h >> 14u, h >> 20u) & 63u) / 63.0;
            float bob = 0.1 * sin(frameTimeCounter * 3.0 + float(h >> 26u));
            vec3 toGrain = (vec3(cell) + 0.15 + 0.7 * jitter) * GRAIN_CELL + vec3(0.0, bob, 0.0) - shift - eye;
            float depth = dot(toGrain, -gbufferModelViewInverse[2].xyz);
            float t = length(toGrain);
            if (toGrain.y >= -2.0 && toGrain.y <= 3.0 && depth >= 0.5 && t > GRAIN_NEAR && t < GRAIN_REACH) {
                float alpha = smoothstep(GRAIN_NEAR, GRAIN_NEAR + 2.0, t) * (1.0 - smoothstep(GRAIN_REACH - 6.0, GRAIN_REACH, t))
                            * smoothstep(3.0, 2.0, toGrain.y);
                float grain = ((h & (1u << 31u)) != 0u ? 0.0 : 1.0) + min(alpha, 0.999);
                vec4 clip = gbufferProjection * vec4(dot(toGrain, gbufferModelViewInverse[0].xyz),
                                                     dot(toGrain, gbufferModelViewInverse[1].xyz), -depth, 1.0);
                vec2 spot = (clip.xy / clip.w * 0.5 + 0.5) * size;
                vec2 extent = 0.25 * GRAIN_SIZE / depth * vec2(gbufferProjection[0][0], gbufferProjection[1][1]) * size;
                ivec2 low = max(ivec2(ceil(spot - extent - 0.5)), ivec2(0));
                ivec2 high = min(min(ivec2(floor(spot + extent - 0.5)), ivec2(size) - 1), low + 11);
                for (int y = low.y; y <= high.y; y++) {
                    for (int x = low.x; x <= high.x; x++) {
                        ivec2 pixel = ivec2(x, y);
                        float surface = texelFetch(depthtex0, pixel, 0).r;
                        if (surface < 0.56) {
                            continue;
                        }
                        if (surface < 1.0 - 1.0e-6) {
                            vec4 view = gbufferProjectionInverse * vec4(vec3((vec2(pixel) + 0.5) / size, surface) * 2.0 - 1.0, 1.0);
                            if (length(view.xyz / view.w) <= t) {
                                continue;
                            }
                        }
                        float nearer = imageLoad(colorimg11, pixel).x;
                        if (nearer > 0.0 && nearer <= t) {
                            continue;
                        }
                        imageStore(colorimg11, pixel, vec4(t, grain, 0.0, 0.0));
                    }
                }
            }
        }
    }
#endif
#ifdef MOTES_COMPUTE
    int mask = MotesActiveMask();
    if (mask != 0) {
#ifdef BIOME_MOTES
        if ((mask & 1) != 0) {
            MoteLook look = MoteLook(4.0, 0.22, vec3(0.0, 0.3 * frameTimeCounter, 0.0), -7.0, 9.0, MOTE_END, 0.5, 0.5, 0.25, 0.0);
            StampMoteKind(0, look, id, size);
        }
#if defined RC || GROUND_MAP_ACTIVE == 1
        if ((mask & 2) != 0) {
            MoteLook look = MoteLook(1.5, 0.32 * float(POLLEN_DENSITY), vec3(0.0), 0.0, 0.0, MOTE_POLLEN, 0.45, 0.35, 0.40, 5.0);
            StampMoteKind(1, look, id, size);
        }
#endif
        if ((mask & 4) != 0) {
            vec3 fall = vec3(WIND_DIRECTION.x * 0.15, -0.30, WIND_DIRECTION.y * 0.15) * frameTimeCounter;
            MoteLook look = MoteLook(2.0, 0.20, fall, -2.0, 3.0, MOTE_PETAL, 0.6, 0.3, 1.5, 0.0);
            StampMoteKind(2, look, id, size);
        }
        if ((mask & 8) != 0) {
            MoteLook look = MoteLook(3.0, 0.14, vec3(0.0), -1.5, 3.0, MOTE_FIREFLY, 0.45, 0.25, 0.35, 0.0);
            StampMoteKind(3, look, id, size);
        }
#endif
#ifdef ATMOSPHERE_CAVE_DUST
        if ((mask & 16) != 0) {
            vec3 drift = vec3(0.05, 0.02, 0.03) * frameTimeCounter;
            MoteLook look = MoteLook(2.0, 0.25 * float(CAVE_DUST_AMOUNT), drift, -3.0, 4.0, MOTE_CAVE, 0.4, 0.3, 0.5, 0.0);
            StampMoteKind(4, look, id, size);
        }
#endif
    }
#endif
#endif
}
