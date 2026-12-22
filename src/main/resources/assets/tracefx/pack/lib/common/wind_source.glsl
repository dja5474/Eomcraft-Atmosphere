#ifndef WIND_SOURCE_GLSL
#define WIND_SOURCE_GLSL

uniform float livingWindActive;
uniform float livingWindStrength;
uniform float livingWindDirectionX;
uniform float livingWindDirectionZ;
uniform float livingWindAmplitude;
uniform float livingWindTime;
uniform float livingWindStormOffsetX;
uniform float livingWindStormOffsetZ;

const vec2 TRACE_WIND_DIRECTION = vec2(0.894, 0.447);

struct TraceWind {
    vec2 direction;
    float strength;
    float clock;
    vec2 drift;
    float amplitude;
};

TraceWind GetTraceWind(float time, float rain, float thunder) {
    TraceWind wind;
    vec2 living = vec2(livingWindDirectionX, livingWindDirectionZ);
    if (livingWindActive > 0.5) {
        wind.direction = dot(living, living) > 1.0e-8 ? normalize(living) : TRACE_WIND_DIRECTION;
        wind.strength = clamp(livingWindStrength, 0.0, 2.5);
        wind.clock = livingWindTime;
        wind.drift = vec2(livingWindStormOffsetX, livingWindStormOffsetZ);
        wind.amplitude = clamp(livingWindAmplitude, 0.0, 3.0);
        return wind;
    }
    float swell = 0.5 + 0.5 * sin(time * 0.139626);
    wind.direction = TRACE_WIND_DIRECTION;
    wind.strength = 0.45 + 0.20 * swell + 0.45 * rain + 0.55 * thunder;
    wind.clock = time;
    wind.drift = vec2(8192.0, 4096.0) * (time / 3600.0);
    wind.amplitude = 1.0;
    return wind;
}

#endif
