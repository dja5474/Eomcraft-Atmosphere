#ifndef BLOCK_LIGHT_GLSL
#define BLOCK_LIGHT_GLSL

#include "/lib/rc/rc_voxel_bits.glsl"
#include "/lib/rc/rc_light_color.glsl"
#include "/lib/lighting/lightmap.glsl"
#ifdef RC_HANDHELD_LIGHT
#define RC_HELD_LIGHT_LEVEL_ONLY
#include "/lib/rc/rc_held_light.glsl"
#else
uniform vec3 eyePosition;
#if LIGHT_FLICKER > 0
#include "/lib/lighting/flicker.glsl"
#endif
#endif

struct BlockSurface {
    vec3 player;
    vec3 normal;
    vec3 camera;
    bool holder;
};

BlockSurface forwardBlockSurface = BlockSurface(vec3(0.0), vec3(0.0, 1.0, 0.0), vec3(0.0), false);
bool forwardBlockSet = false;

void SetBlockSurface(vec3 playerPos, vec3 normal, vec3 camera, bool holder) {
    forwardBlockSurface = BlockSurface(playerPos, normal, camera, holder);
    forwardBlockSet = true;
}

vec3 BlockHolderPoint(BlockSurface surface) {
    vec3 eye = eyePosition - surface.camera;
    vec2 across = mix(surface.player.xz, eye.xz, 0.7);
    return vec3(across.x, clamp(surface.player.y, eye.y - 1.45, eye.y), across.y);
}

#ifdef FLOOD_ONLY
uniform sampler3D rcFloodSampler;

const bool FLOOD_FACING = float(RC_LIGHT_DIRECTION) > 0.0;

#ifdef RC_LIGHT_CACHE
#include "/lib/rc/rc_far_grid.glsl"
uniform sampler3D rcFarFloodSampler;

vec4 FloodFarColor(vec3 point, vec3 camera) {
    ivec3 cameraBlock = ivec3(floor(camera));
    ivec3 windowMin = RcFarWindowMinAt(cameraBlock);
    vec3 grid = (point + (camera - vec3(cameraBlock)) + vec3(cameraBlock & 3)) * 0.25 - 0.5;
    ivec3 base = ivec3(floor(grid));
    vec3 f = grid - vec3(base);
    base += cameraBlock >> 2;
    vec3 sum = vec3(0.0);
    float weightSum = 0.0;
    for (int k = 0; k < 8; k++) {
        ivec3 corner = ivec3(k & 1, (k >> 1) & 1, k >> 2);
        vec3 w3 = mix(1.0 - f, f, vec3(corner));
        float weight = w3.x * w3.y * w3.z;
        ivec3 cell = base + corner;
        if (weight <= 1.0e-4 || !RcFarCellInWindow(cell, windowMin)) {
            continue;
        }
        sum += texelFetch(rcFarFloodSampler, RcFarFloodCoord(cell), 0).rgb * weight;
        weightSum += weight;
    }
    return weightSum > 0.0 ? vec4(sum / weightSum, weightSum) : vec4(0.0);
}
#endif

vec3 FloodLightHue(BlockSurface surface) {
    vec3 outer = RcBlockLightColor(vec4(0.0));
    float fade = RcFade(surface.player);
#ifdef RC_LIGHT_CACHE
    if (fade < 1.0) {
        vec3 p = surface.player;
        float reach = max(abs(p.x), max(abs(p.y), abs(p.z)));
        outer = mix(outer, RcBlockLightColor(FloodFarColor(p + surface.normal * 0.5, surface.camera)),
                    1.0 - smoothstep(100.0, 124.0, reach));
    }
#endif
    if (fade <= 0.0) {
        return outer;
    }
    vec3 point = surface.holder ? BlockHolderPoint(surface) : surface.player;
    vec3 n = surface.holder ? vec3(0.0, 1.0, 0.0) : surface.normal;
    vec3 absN = abs(n);
    vec3 axis = absN.x > max(absN.y, absN.z) ? vec3(1.0, 0.0, 0.0)
              : (absN.y >= absN.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
    float s = dot(n, axis) < 0.0 ? -1.0 : 1.0;
    vec3 tangentA = axis.x > 0.5 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 tangentB = axis.z > 0.5 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);

    vec3 cameraBlock = floor(surface.camera);
    vec3 local = point + (surface.camera - cameraBlock);
    float nearLayer = dot(floor(local + axis * (s * RC_FRONT_NEAR)), axis);
    float along = dot(local, axis);
    vec2 centers = vec2(nearLayer + 0.5, nearLayer + 0.5 + s);
    vec2 hueLayers = clamp(1.0 - abs(along + 0.5 * s - centers), 0.0, 1.0);
    vec2 faceLayers = clamp(1.0 - abs(along + RC_FRONT_FAR * s - centers), 0.0, 1.0);
    vec2 tangent = vec2(dot(local, tangentA), dot(local, tangentB)) - 0.5;
    vec2 tangentBase = floor(tangent);
    vec2 tf = tangent - tangentBase;

    vec3 hueSum = vec3(0.0);
    float hueWeight = 0.0;
    float centerSum = 0.0;
    float centerWeight = 0.0;
    float levels[8];
    for (int k = 0; k < 8; k++) {
        float layer = float(k >> 2);
        vec2 corner = vec2(k & 1, (k >> 1) & 1);
        vec2 wt2 = mix(1.0 - tf, tf, corner);
        float wt = wt2.x * wt2.y;
        float wHue = mix(hueLayers.x, hueLayers.y, layer) * wt;
        levels[k] = -1.0;
        if (!FLOOD_FACING && wHue <= 1.0e-4) {
            continue;
        }
        vec3 cell = axis * (nearLayer + layer * s) + tangentA * (tangentBase.x + corner.x)
                  + tangentB * (tangentBase.y + corner.y);
        vec3 flood = texelFetch(rcFloodSampler, ivec3(cameraBlock + cell) & 127, 0).rgb;
        float level = max(flood.r, max(flood.g, flood.b));
        if (level <= 0.0) {
            continue;
        }
        levels[k] = level;
        hueSum += flood * wHue;
        hueWeight += wHue;
        float wFace = mix(faceLayers.x, faceLayers.y, layer) * wt;
        centerSum += level * wFace;
        centerWeight += wFace;
    }
    vec3 floodColor = hueWeight > 0.0 ? RcBlockLightColor(vec4(hueSum / hueWeight, hueWeight)) : outer;

    float facing = 0.0;
    if (FLOOD_FACING && !surface.holder && centerWeight > 1.0e-4) {
        float center = centerSum / centerWeight;
        if (center > 1.0e-4) {
            float slope = 0.0;
            for (int k = 0; k < 8; k++) {
                vec2 corner = vec2(k & 1, (k >> 1) & 1);
                vec2 wt2 = mix(1.0 - tf, tf, corner);
                float level = levels[k] < 0.0 ? center : levels[k];
                slope += level * wt2.x * wt2.y * ((k >> 2) == 1 ? 1.0 : -1.0);
            }
            facing = clamp(slope / (center * 2.0 * (1.0 - RC_FLOOD_FALLOFF)), -1.0, 1.0)
                   * smoothstep(0.0, 0.02, center);
        }
    }
    return mix(outer, floodColor, fade) * max(1.0 + float(RC_LIGHT_DIRECTION) * 0.6 * fade * facing, 0.0);
}
#endif

#ifdef RC_HANDHELD_LIGHT
vec3 BlockHeldLight(vec3 blockPart, BlockSurface surface, float skyLevel) {
    vec3 handColor;
    float handLevel = RcHeldLight(handColor);
    if (handLevel <= 0.0) {
        return blockPart;
    }
    vec3 point = surface.holder ? BlockHolderPoint(surface) : surface.player;
    vec3 toHand = eyePosition - surface.camera - vec3(0.0, 0.3, 0.0) - point;
    float level = min(handLevel + 0.5 - length(toHand), handLevel);
    if (level <= 0.0) {
        return blockPart;
    }
    vec3 handPart = max(texture(lightmap, vec2((level + 0.5) / 16.0, skyLevel)).rgb
                      - texture(lightmap, vec2(0.5 / 16.0, skyLevel)).rgb, 0.0);
    float shown = max(handPart.r, max(handPart.g, handPart.b));
    shown *= smoothstep(0.004, 0.012, shown);
    float direction = surface.holder ? 0.0 : dot(surface.normal, normalize(toHand));
    vec3 handHue = RcBlockLightColor(vec4(handColor, 1.0))
                 * max(1.0 + float(RC_LIGHT_DIRECTION) * 0.6 * direction, 0.0);
    float staticPeak = RcLuminance(blockPart);
    if (RcLuminance(handHue) * shown <= staticPeak) {
        return blockPart;
    }
    vec3 handColored = handHue * shown;
    float handPeak = RcLuminance(handColored);
    return blockPart + handColored * max(1.0 - staticPeak / max(handPeak, 1.0e-5), 0.0);
}
#endif

vec3 BlockLightSurface(vec3 blockPart, float skyLevel) {
    BlockSurface surface = forwardBlockSurface;
#ifdef FLOOD_ONLY
    float blockLight = max(blockPart.r, max(blockPart.g, blockPart.b));
    if (blockLight > 0.0) {
        blockPart = FloodLightHue(surface) * blockLight;
    }
#endif
#ifdef RC_HANDHELD_LIGHT
    blockPart = BlockHeldLight(blockPart, surface, skyLevel);
#endif
#if LIGHT_FLICKER > 0
    blockPart *= BlockFlicker(surface.player + surface.camera);
#endif
    return blockPart;
}

#endif
