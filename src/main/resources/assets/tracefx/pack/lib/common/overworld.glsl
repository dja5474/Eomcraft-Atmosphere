#ifndef OVERWORLD_GLSL
#define OVERWORLD_GLSL

#if defined TRACE_END
bool IsOverworldSky() {
    return false;
}

bool IsNether() {
    return false;
}

bool IsEnd() {
    return true;
}
#else
uniform bool hasSkylight;
uniform bool hasCeiling;
uniform bool overworldSky;

bool IsOverworldSky() {
    return overworldSky;
}

bool IsNether() {
    return !hasSkylight && hasCeiling;
}

bool IsEnd() {
    return !hasSkylight && !hasCeiling;
}
#endif

#endif
