#ifndef SHORE_MAP_GLSL
#define SHORE_MAP_GLSL

/*
const int colortex13Format = RGBA8;
const bool colortex13Clear = false;
*/

const int SHORE_MAP_SIZE = 1024;
const float SHORE_SURFACE_HEIGHT = 0.79;
#if WATER_STYLE == 2
const int SHORE_CONTACT_FRAMES = 38;
#else
const int SHORE_CONTACT_FRAMES = 96;
#endif
const float SHORE_CONTACT_SHRINK = 0.0075;

ivec2 ShoreContactTexel(ivec2 quarter) {
    return (quarter & (SHORE_MAP_SIZE - 1)) + ivec2(0, 2 * SHORE_MAP_SIZE);
}

uint ShoreContactTile(ivec2 quarter) {
    ivec2 tile = (quarter >> 10) & 15;
    return uint(tile.x | (tile.y << 4));
}

ivec2 ShoreContactAreaTexel(ivec2 quarter) {
    return ((quarter >> 3) & 127) + ivec2(0, 3 * SHORE_MAP_SIZE);
}

ivec2 ShoreMapTexel(ivec2 column, bool water) {
    ivec2 wrapped = column & (SHORE_MAP_SIZE - 1);
    return ivec2(wrapped.x, wrapped.y + (water ? SHORE_MAP_SIZE : 0));
}

uint ShoreMapTile(ivec2 column) {
    ivec2 tile = (column >> 10) & 15;
    return uint(tile.x | (tile.y << 4));
}

#ifdef SHORE_MAP_WRITER
layout(rgba8) uniform image2D colorimg13;

int ShoreMapWaterLevel(ivec2 column) {
    uvec4 bytes = uvec4(imageLoad(colorimg13, ShoreMapTexel(column, true)) * 255.0 + 0.5);
    if (bytes.y < 128u || bytes.z != ShoreMapTile(column)) {
        return -1000;
    }
    return int(bytes.x | ((bytes.y & 1u) << 8u)) - 128;
}

void ShoreContactStore(ivec2 quarter) {
    vec4 bytes = vec4(float(frameCounter & 255), float((frameCounter >> 8) & 255),
                      float(ShoreContactTile(quarter)), 255.0);
    imageStore(colorimg13, ShoreContactTexel(quarter), bytes / 255.0);
#if WATER_STYLE == 2
    for (int k = 0; k < 4; k++) {
        imageStore(colorimg13, ShoreContactAreaTexel(quarter + ivec2(k & 1, k >> 1) * 4 - 2), bytes / 255.0);
    }
#endif
}

uint ShoreMapStamp() {
    return uint(frameCounter >> 5) & 255u;
}

void ShoreMapStore(ivec2 column, int level, bool water) {
    uint value = uint(clamp(level + 128, 0, 511));
    vec4 bytes = vec4(float(value & 255u), float((value >> 8u) | 128u), float(ShoreMapTile(column)),
                      water ? float(ShoreMapStamp()) : 0.0);
    imageStore(colorimg13, ShoreMapTexel(column, water), bytes / 255.0);
}

void ShoreMapSolid(ivec3 block, bool topFace) {
    ShoreMapStore(block.xz, block.y, false);
    ivec2 waterTexel = ShoreMapTexel(block.xz, true);
    uvec4 water = uvec4(imageLoad(colorimg13, waterTexel) * 255.0 + 0.5);
    int level = int(water.x | ((water.y & 1u) << 8u)) - 128;
    if (water.y >= 128u && water.z == ShoreMapTile(block.xz) && (level == block.y || (topFace && level > block.y))
        && ((ShoreMapStamp() - water.w) & 255u) > 4u) {
        imageStore(colorimg13, waterTexel, vec4(0.0));
    }
}
#else
uniform sampler2D colortex13;
uniform int frameCounter;

int ShoreMapLevel(ivec2 column, bool water) {
    uvec4 bytes = uvec4(texelFetch(colortex13, ShoreMapTexel(column, water), 0) * 255.0 + 0.5);
    if (bytes.y < 128u || bytes.z != ShoreMapTile(column)) {
        return -1000;
    }
    return int(bytes.x | ((bytes.y & 1u) << 8u)) - 128;
}

bool ShoreMapSolidAt(ivec2 column, int waterLevel) {
    return ShoreMapLevel(column, false) >= waterLevel && ShoreMapLevel(column, true) < waterLevel;
}

bool ShoreMapFalling(ivec2 column, int waterLevel) {
    ivec4 sides = ivec4(ShoreMapLevel(column + ivec2(1, 0), true), ShoreMapLevel(column - ivec2(1, 0), true),
                        ShoreMapLevel(column + ivec2(0, 1), true), ShoreMapLevel(column - ivec2(0, 1), true));
    ivec4 seen = ivec4(greaterThan(sides, ivec4(-1000)));
    return any(greaterThan(sides, ivec4(waterLevel))) && any(greaterThan(seen * (waterLevel - sides), ivec4(0)));
}

bool ShoreMapLand(ivec2 column, int waterLevel) {
    return ShoreMapSolidAt(column, waterLevel)
        && (ShoreMapSolidAt(column + ivec2(1, 0), waterLevel) || ShoreMapSolidAt(column - ivec2(1, 0), waterLevel)
            || ShoreMapSolidAt(column + ivec2(0, 1), waterLevel) || ShoreMapSolidAt(column - ivec2(0, 1), waterLevel));
}

float ShoreMapDistance(ivec2 column, vec2 inCell, int waterLevel, float reach) {
    float shore = 1.0e3;
    for (int k = 0; k < 9; k++) {
        ivec2 offset = ivec2(k % 3 - 1, k / 3 - 1);
        vec2 gap = max(max(vec2(offset) - inCell, inCell - vec2(offset) - 1.0), 0.0);
        float distanceTo = length(gap);
        if (k == 4 || distanceTo >= min(shore, reach)) {
            continue;
        }
        if (ShoreMapLand(column + offset, waterLevel)) {
            shore = distanceTo;
        }
    }
    return shore;
}

#if WATER_STYLE == 2
const float SHORE_WAKE_START = 0.20;
const float SHORE_WAKE_GROWTH = 0.40;
const int SHORE_WAKE_HOLD = 4;

vec2 ShoreContactWake(ivec2 quarter, vec2 inQuarter) {
    float front = 1.0e3;
    float life = 0.0;
    uvec4 area = uvec4(texelFetch(colortex13, ShoreContactAreaTexel(quarter), 0) * 255.0 + 0.5);
    if (area.w < 128u || ((frameCounter - int(area.x | (area.y << 8u))) & 65535) >= SHORE_CONTACT_FRAMES) {
        return vec2(front, life);
    }
    for (int z = -2; z <= 2; z++) {
        for (int x = -2; x <= 2; x++) {
            ivec2 offset = ivec2(x, z);
            uvec4 bytes = uvec4(texelFetch(colortex13, ShoreContactTexel(quarter + offset), 0) * 255.0 + 0.5);
            if (bytes.w < 128u || bytes.z != ShoreContactTile(quarter + offset)) {
                continue;
            }
            int age = (frameCounter - int(bytes.x | (bytes.y << 8u))) & 65535;
            if (age >= SHORE_CONTACT_FRAMES) {
                continue;
            }
            float spent = float(max(age - SHORE_WAKE_HOLD, 0)) / float(SHORE_CONTACT_FRAMES - SHORE_WAKE_HOLD);
            float edge = length(vec2(offset) + 0.5 - inQuarter) * 0.25 - SHORE_WAKE_START
                       - SHORE_WAKE_GROWTH * spent;
            float blend = clamp(0.5 + (front - edge) / 0.24, 0.0, 1.0);
            front = mix(front, edge, blend) - 0.12 * blend * (1.0 - blend);
            life = mix(life, 1.0 - spent, blend);
        }
    }
    return vec2(front, life);
}

vec2 ShoreContactWakeAt(vec3 playerPoint) {
    vec3 local = playerPoint + fract(cameraPosition);
    vec2 quarter = floor(local.xz * 4.0);
    ivec3 cameraBlock = ivec3(floor(cameraPosition));
    vec2 wake = ShoreContactWake(cameraBlock.xz * 4 + ivec2(quarter), local.xz * 4.0 - quarter);
    if (wake.x < 0.5 && ShoreMapFalling(cameraBlock.xz + ivec2(floor(local.xz)),
                                        cameraBlock.y + int(floor(local.y - 0.001)))) {
        wake.x = 1.0e3;
    }
    return wake;
}
#else
float ShoreContactDistance(ivec2 quarter, vec2 inQuarter) {
    float nearest = 1.0e3;
    for (int k = 0; k < 9; k++) {
        ivec2 offset = ivec2(k % 3 - 1, k / 3 - 1);
        uvec4 bytes = uvec4(texelFetch(colortex13, ShoreContactTexel(quarter + offset), 0) * 255.0 + 0.5);
        if (bytes.w < 128u || bytes.z != ShoreContactTile(quarter + offset)) {
            continue;
        }
        int age = (frameCounter - int(bytes.x | (bytes.y << 8u))) & 65535;
        if (age >= SHORE_CONTACT_FRAMES) {
            continue;
        }
        vec2 gap = max(max(vec2(offset) - inQuarter, inQuarter - vec2(offset) - 1.0), 0.0);
        nearest = min(nearest, length(gap) * 0.25 + float(age) * SHORE_CONTACT_SHRINK);
    }
    return nearest;
}
#endif

float ShoreMapDistanceAt(vec3 playerPoint, float reach) {
    vec3 local = playerPoint + fract(cameraPosition);
    vec2 cell = floor(local.xz);
    ivec3 cameraBlock = ivec3(floor(cameraPosition));
    int waterLevel = cameraBlock.y + int(floor(local.y - 0.001));
    ivec2 column = cameraBlock.xz + ivec2(cell);
#if WATER_STYLE == 1
    float land = 1.0e3;
#else
    float land = ShoreMapDistance(column, local.xz - cell, waterLevel, reach);
#endif
#if WATER_STYLE == 2 || !defined WATER_WAKES
    float shore = land;
#else
    vec2 quarter = floor(local.xz * 4.0);
    float contact = ShoreContactDistance(cameraBlock.xz * 4 + ivec2(quarter), local.xz * 4.0 - quarter);
    float shore = min(land, contact);
#endif
    return shore < 1.0e3 && ShoreMapFalling(column, waterLevel) ? 1.0e3 : shore;
}
#endif

#endif
