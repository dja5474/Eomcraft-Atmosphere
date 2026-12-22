#include "/lib/settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const ivec3 workGroups = ivec3(16, 16, 1);

#if SHORE_SHADOW_SOURCE > 0 && WATER_STYLE != 1
uniform vec3 cameraPosition;
uniform int frameCounter;

#if SHORE_SHADOW_SOURCE == 1
#include "/lib/rc/rc_voxel_bits.glsl"
uniform usampler3D rcVoxelSampler;
#else
#include "/lib/atmosphere/ground_map.glsl"
#endif
#define SHORE_MAP_WRITER
#include "/lib/water/shore_map.glsl"
#endif

void main() {
#if SHORE_SHADOW_SOURCE > 0 && WATER_STYLE != 1
    ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
    if (any(greaterThan(abs(cell - 64), ivec2(int(SHORE_SHADOW_REACH) - 1)))) {
        return;
    }
    ivec3 cameraBlock = ivec3(floor(cameraPosition));
    ivec2 column = cameraBlock.xz + cell - 64;
    int waterLevel = -1000;
    int nearest = 1000;
    for (int k = 0; k < 25; k++) {
        int level = ShoreMapWaterLevel(column + ivec2(k % 5 - 2, k / 5 - 2));
        if (level > -1000 && abs(level - cameraBlock.y) < nearest) {
            nearest = abs(level - cameraBlock.y);
            waterLevel = level;
        }
    }
    if (waterLevel == -1000) {
        return;
    }
#if SHORE_SHADOW_SOURCE == 1
    int y = waterLevel - cameraBlock.y + 64;
    if (y < 0 || y >= 128) {
        return;
    }
    bool solid = (texelFetch(rcVoxelSampler, ivec3(cell.x, y, cell.y), 0).r & RC_SOLID_BIT) != 0u;
    ShoreMapStore(column, solid ? waterLevel : waterLevel - 1, false);
#else
    uint ground = GroundMapAt(vec2(cell) + 0.5);
    if (ground == 0u) {
        return;
    }
    ShoreMapStore(column, int(ceil(float(ground >> 17u) / 16.0 - 64.0)) - 1, false);
#endif
#endif
}
