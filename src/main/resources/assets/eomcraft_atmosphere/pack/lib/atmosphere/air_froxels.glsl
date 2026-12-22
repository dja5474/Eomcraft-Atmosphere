#ifndef AIR_FROXELS_GLSL
#define AIR_FROXELS_GLSL

#ifdef SHAFTS_FROXELS
const int AIR_FROXEL_X = 192;
const int AIR_FROXEL_Y = 108;
const int AIR_FROXEL_Z = 44;
#else
const int AIR_FROXEL_X = 160;
const int AIR_FROXEL_Y = 90;
const int AIR_FROXEL_Z = 64;
#endif
const float AIR_FROXEL_DISTANCE = 160.0;

float AirFroxelEdge(float k) {
    float w = k / float(AIR_FROXEL_Z);
    return AIR_FROXEL_DISTANCE * w * w;
}

vec3 AirFroxelCoord(vec2 uv, float distance) {
    float w = sqrt(clamp(distance / AIR_FROXEL_DISTANCE, 0.0, 1.0));
    vec3 halfCell = 0.5 / vec3(AIR_FROXEL_X, AIR_FROXEL_Y, AIR_FROXEL_Z);
    return clamp(vec3(uv, w - halfCell.z), halfCell, 1.0 - halfCell);
}

#endif
