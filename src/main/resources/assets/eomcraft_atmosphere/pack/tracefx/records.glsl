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

#ifdef TFX_PLAIN
uniform usampler2D tfxRecordData;

uvec4 TfxRecordPart(uint index, int part) {
    return texelFetch(tfxRecordData, ivec2(int(index & 255u) * 4 + part, int(index >> 8u)), 0);
}

uint TfxRecordHead(uint index) {
    return TfxRecordPart(index, 0).x;
}

TfxRecord TfxGetRecord(uint index) {
    TfxRecord record;
    uvec4 first = TfxRecordPart(index, 0);
    record.head = first.x;
    record.color = first.y;
    record.uv0 = first.z;
    record.uv1 = first.w;
    for (int i = 0; i < 3; i++) {
        uvec4 four = TfxRecordPart(index, i + 1);
        record.boxes[i * 4] = four.x;
        record.boxes[i * 4 + 1] = four.y;
        record.boxes[i * 4 + 2] = four.z;
        record.boxes[i * 4 + 3] = four.w;
    }
    return record;
}
#else
layout(std430, binding = 7) readonly buffer TfxRecords {
    TfxRecord tfxRecords[];
};
#define TfxRecordHead(index) tfxRecords[index].head
#define TfxGetRecord(index) tfxRecords[index]
#endif

vec3 TfxBoxMin(uint box) {
    return vec3(uvec3(box, box >> 5u, box >> 10u) & 31u) / 16.0;
}

vec3 TfxBoxMax(uint box) {
    return vec3(uvec3(box >> 15u, box >> 20u, box >> 25u) & 31u) / 16.0;
}

#endif
