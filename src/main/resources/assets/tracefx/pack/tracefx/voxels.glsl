#ifndef TFX_VOXELS_GLSL
#define TFX_VOXELS_GLSL

// The blocks around the camera, filled by VoxelGrid.java.
const ivec3 TFX_GRID = ivec3(256, 128, 256);
const uint TFX_CUBE = 1u;
const uint TFX_BOXES = 2u;
const uint TFX_CROSS = 3u;
const uint TFX_CUTOUT = 4u;
const uint TFX_LEAVES = 1u << 8u;
const uint TFX_PLANT = 1u << 9u;
const uint TFX_BLOCK_ENTITY = 1u << 10u;
const uint TFX_TRANSLUCENT = 1u << 11u;
const uint TFX_NO_GROUND = 1u << 12u;
const uint TFX_SAND = 1u << 13u;
const uint TFX_GLOWS = 1u << 14u;
const uint TFX_WATER = 1u << 20u;
const uint TFX_POTTED = 1u << 21u;

uniform usampler3D tfxVoxels;
uniform usampler3D tfxSections;

bool TfxInGrid(ivec3 block) {
    ivec3 local = block - tfxGridMin;
    return all(greaterThanEqual(local, ivec3(0))) && all(lessThan(local, TFX_GRID));
}

bool TfxSectionFilled(ivec3 block) {
    return texelFetch(tfxSections, (block >> 4) & ivec3(15, 7, 15), 0).r != 0u;
}

uint TfxVoxel(ivec3 block) {
    if (!TfxInGrid(block) || !TfxSectionFilled(block)) {
        return 0u;
    }
    return texelFetch(tfxVoxels, block & (TFX_GRID - 1), 0).r;
}

#endif
