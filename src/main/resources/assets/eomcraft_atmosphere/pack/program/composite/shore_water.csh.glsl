#include "/lib/settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const ivec3 workGroups = ivec3(16, 16, 1);

#if SHORE_SHADOW_SOURCE > 0 && defined SHORE_MAP_ACTIVE
uniform vec3 cameraPosition;
uniform int frameCounter;

#if SHORE_SHADOW_SOURCE == 1
#include "/lib/rc/rc_voxel_bits.glsl"
uniform usampler3D rcLightSampler;
#else
#include "/lib/atmosphere/ground_map.glsl"
#endif
#define SHORE_MAP_WRITER
#include "/lib/water/shore_map.glsl"

const int SHORE_SHADOW_BELOW = 32;
const int SHORE_SHADOW_ABOVE = 24;
#endif

void main() {
#if SHORE_SHADOW_SOURCE > 0 && defined SHORE_MAP_ACTIVE
    ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
    if (any(greaterThan(abs(cell - 64), ivec2(int(SHORE_SHADOW_REACH) - 1)))) {
        return;
    }
    ivec3 cameraBlock = ivec3(floor(cameraPosition));
    ivec2 column = cameraBlock.xz + cell - 64;
    int level = -1000;
#if SHORE_SHADOW_SOURCE == 1
    int nearest = 1000;
    for (int y = 64 - SHORE_SHADOW_BELOW; y <= 64 + SHORE_SHADOW_ABOVE; y++) {
        bool water = (texelFetch(rcLightSampler, ivec3(cell.x, y, cell.y), 0).r & RC_WATER_BIT) != 0u;
        if (water && abs(y - 64) < nearest) {
            nearest = abs(y - 64);
            level = cameraBlock.y + y - 64;
        }
    }
#else
    level = GroundMapWaterLevel(cell);
#endif
    int below = cameraBlock.y - SHORE_SHADOW_BELOW;
    int above = cameraBlock.y + SHORE_SHADOW_ABOVE;
    if (level >= below && level <= above) {
        ShoreMapStore(column, level, true);
        return;
    }
    int stored = ShoreMapWaterLevel(column);
    if (stored >= below && stored <= above) {
        imageStore(colorimg13, ShoreMapTexel(column, true), vec4(0.0));
    }
#endif
}
