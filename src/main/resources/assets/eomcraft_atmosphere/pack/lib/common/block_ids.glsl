#ifndef BLOCK_IDS_GLSL
#define BLOCK_IDS_GLSL


const float BLOCK_WATER = 10010.0;
const float BLOCK_GLASS = 10020.0;
const float BLOCK_WEB = 10027.0;
const float BLOCK_LAVA = 10035.0;
const float BLOCK_PORTAL = 10037.0;
const float BLOCK_SNOW = 10050.0;
const float BLOCK_SNOW_LAYER = 10051.0;
const float BLOCK_SAND = 10060.0;

bool IsLeavesId(float id) {
    return id == 10000.0 || id == 10011.0 || id == 10017.0;
}

bool IsPlantId(float id) {
    return (id >= 10001.0 && id <= 10009.0) || (id >= 10012.0 && id <= 10016.0) || id == 10018.0;
}

bool IsFoliageId(float id) {
    return IsLeavesId(id) || IsPlantId(id);
}

bool IsSeeThroughId(float id) {
    return id == BLOCK_GLASS || id == BLOCK_WEB || id == BLOCK_SNOW_LAYER;
}

bool IsThinId(float id) {
    return id >= 10021.0 && id <= 10026.0;
}

bool IsSmallLightId(float id) {
    return id >= 10030.0 && id <= 10032.0;
}

bool IsLightNotBlockId(float id) {
    return id >= 10030.0 && id <= 10034.0;
}

const int WAVE_NONE = 0;
const int WAVE_GROUND = 1;
const int WAVE_DOUBLE_LOWER = 2;
const int WAVE_DOUBLE_UPPER = 3;
const int WAVE_WHOLE = 4;
const int WAVE_LEAVES = 5;
const int WAVE_WATER = 6;
const int WAVE_WATER_WHOLE = 7;
const int WAVE_HANGING = 8;

int WaveKind(float id) {
    if (IsLeavesId(id)) {
        return WAVE_LEAVES;
    }
#ifdef WAVING_LEAVES_ONLY
    return WAVE_NONE;
#endif
    if (id == 10004.0 || !IsPlantId(id)) {
        return WAVE_NONE;
    }
    if (id == 10005.0) {
        return WAVE_DOUBLE_LOWER;
    }
    if (id == 10006.0) {
        return WAVE_DOUBLE_UPPER;
    }
    if (id == 10007.0) {
        return WAVE_WHOLE;
    }
    if (id == 10018.0) {
        return WAVE_HANGING;
    }
    if (id == 10008.0) {
        return WAVE_WATER;
    }
    if (id == 10009.0) {
        return WAVE_WATER_WHOLE;
    }
    return WAVE_GROUND;
}

#endif
