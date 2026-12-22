#ifndef GROUND_MAP_GLSL
#define GROUND_MAP_GLSL

const uint GROUND_MAP_GLOW_BIT = 1u << 16u;

uint GroundMapPack(float worldTop, vec3 color, bool glows, bool sand) {
    uint height = uint(clamp((worldTop + 64.0) * 16.0 + 0.5, 1.0, 8191.0));
    uvec3 bits = uvec3(clamp(color, 0.0, 1.0) * vec3(31.0, 63.0, 15.0) + 0.5);
    return (height << 17u) | (glows ? GROUND_MAP_GLOW_BIT : 0u) | (bits.r << 11u) | (bits.g << 5u) | (bits.b << 1u)
         | (sand ? 1u : 0u);
}

uint GroundMapWaterPack(float relativeY, float worldY) {
    uint near = 255u - uint(min(abs(relativeY), 255.0));
    return (1u << 31u) | (near << 12u) | uint(clamp(worldY + 64.0, 0.0, 4095.0));
}

#ifndef GROUND_MAP_WRITER
uniform usampler2D groundMapSampler;

int GroundMapWaterLevel(ivec2 cell) {
    uint word = texelFetch(groundMapSampler, cell + ivec2(0, 128), 0).r;
    return word == 0u ? -1000 : int(word & 4095u) - 64;
}

uint GroundMapAt(vec2 localXZ) {
    ivec2 cell = ivec2(floor(localXZ));
    if (any(lessThan(cell, ivec2(0))) || any(greaterThanEqual(cell, ivec2(128)))) {
        return 0u;
    }
    return texelFetch(groundMapSampler, cell, 0).r;
}

float GroundMapTop(vec2 localXZ) {
    uint word = GroundMapAt(localXZ);
    return word == 0u ? -1.0e4 : float(word >> 17u) / 16.0 - floor(cameraPosition.y);
}

bool GroundMapGlows(vec2 localXZ) {
    return (GroundMapAt(localXZ) & GROUND_MAP_GLOW_BIT) != 0u;
}

vec3 GroundMapColor(uint word) {
    return vec3(uvec3(word >> 11u, word >> 5u, word >> 1u) & uvec3(31u, 63u, 15u)) / vec3(31.0, 63.0, 15.0);
}

bool GroundMapSand(uint word) {
    return (word & 1u) != 0u;
}
#endif

#endif
