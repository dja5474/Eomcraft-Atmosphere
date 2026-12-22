#ifndef TFX_RECORDS_GLSL
#define TFX_RECORDS_GLSL

#include "/tracefx/voxels.glsl"

struct TfxRecord {
    uint head;
    uint color;
    uint uv0;
    uint uv1;
    uint boxes[12];
};

layout(std430, binding = 7) readonly buffer TfxRecords {
    TfxRecord tfxRecords[];
};

vec3 TfxBoxMin(uint box) {
    return vec3(uvec3(box, box >> 5u, box >> 10u) & 31u) / 16.0;
}

vec3 TfxBoxMax(uint box) {
    return vec3(uvec3(box >> 15u, box >> 20u, box >> 25u) & 31u) / 16.0;
}

#endif
