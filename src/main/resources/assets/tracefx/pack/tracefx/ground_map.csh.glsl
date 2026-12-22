#include "/lib/settings.glsl"
#include "/tracefx/records.glsl"
#define GROUND_MAP_WRITER
#include "/lib/atmosphere/ground_map.glsl"

// The highest ground and the water level nearest to the eye in each column, which Trace collects in its shadow pass.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(r32ui) uniform uimage2D groundMapImg;

void main() {
    ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
    ivec2 column = cell - 64 + tfxCameraBlock.xz;
    uint ground = 0u;
    uint water = 0u;
    bool waterAbove = false;
    int y = tfxGridMin.y + TFX_GRID.y - 1;
    while (y >= tfxGridMin.y) {
        ivec3 block = ivec3(column.x, y, column.y);
        if (!TfxSectionFilled(block)) {
            waterAbove = false;
            y = ((y >> 4) << 4) - 1;
            continue;
        }
        uint word = texelFetch(tfxVoxels, block & (TFX_GRID - 1), 0).r;
        bool isWater = (word & TFX_WATER) != 0u;
        if (isWater && !waterAbove) {
            water = max(water, GroundMapWaterPack(float(y - tfxCameraBlock.y), float(y)));
        }
        waterAbove = isWater;
        uint index = word & 0xFFFFu;
        if (ground == 0u && index != 0u) {
            TfxRecord record = tfxRecords[index];
            uint count = (record.head >> 4u) & 15u;
            if ((record.head & TFX_NO_GROUND) == 0u && count > 0u) {
                float top = 0.0;
                for (uint i = 0u; i < count; i++) {
                    top = max(top, TfxBoxMax(record.boxes[i]).y);
                }
                bool sand = (record.head & TFX_SAND) != 0u;
                vec3 color = sand ? unpackUnorm4x8(record.color).rgb : vec3(0.0);
                ground = GroundMapPack(float(y) + top, color, (record.head & TFX_GLOWS) != 0u, sand);
            }
        }
        y--;
    }
#ifdef GROUND_HEIGHT_WRITE
    imageStore(groundMapImg, cell, uvec4(ground));
#endif
#if SHORE_SHADOW_SOURCE == 2
    imageStore(groundMapImg, cell + ivec2(0, 128), uvec4(water));
#endif
}
