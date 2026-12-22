#ifndef WAVING_GLSL
#define WAVING_GLSL

#include "/lib/common/block_ids.glsl"
#include "/lib/common/wind_source.glsl"

float WaveHash(vec2 cell) {
    return fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.547);
}

float WaveNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    vec2 a = mod(i, 64.0);
    vec2 b = mod(i + 1.0, 64.0);
    return mix(mix(WaveHash(a), WaveHash(vec2(b.x, a.y)), f.x), mix(WaveHash(vec2(a.x, b.y)), WaveHash(b), f.x), f.y);
}

float WaveWeight(int kind, float heightInBlock) {
    if (kind == WAVE_GROUND || kind == WAVE_WATER) {
        return heightInBlock;
    }
    if (kind == WAVE_DOUBLE_LOWER) {
        return 0.5 * heightInBlock;
    }
    if (kind == WAVE_DOUBLE_UPPER) {
        return 0.5 + 0.5 * heightInBlock;
    }
    return 1.0;
}

#ifdef WAVING_TOUCH
vec4 WaveTouch(vec3 fromEye, int kind, float weight) {
    if (kind != WAVE_GROUND && kind != WAVE_DOUBLE_LOWER && kind != WAVE_DOUBLE_UPPER && kind != WAVE_WATER) {
        return vec4(0.0);
    }
    float base = fromEye.y - (kind == WAVE_DOUBLE_UPPER ? 1.5 : 0.5);
    float tall = kind == WAVE_GROUND || kind == WAVE_WATER ? 1.0 : 2.0;
    float overlap = min(0.0, base + tall) - max(-1.62, base);
    float r = length(fromEye.xz);
    float touch = smoothstep(-0.3, 0.2, overlap) * (1.0 - smoothstep(0.35, 1.05, r));
    if (touch <= 0.0) {
        return vec4(0.0);
    }
    float under = smoothstep(-0.3, 0.2, overlap) * (1.0 - smoothstep(0.15, 0.55, r));
    vec2 bend = (r > 1.0e-3 ? fromEye.xz / r : vec2(0.0)) * (0.32 * touch * weight);
    return vec4(bend.x, -0.6 * dot(bend, bend) - 0.55 * under * weight, bend.y, touch);
}
#endif

vec3 WaveOffset(vec3 vertexWorld, vec3 blockCenter, int kind, float heightInBlock, vec3 fromEye, TraceWind wind) {
    float weight = WaveWeight(kind, clamp(heightInBlock, 0.0, 1.0));
    if (kind == WAVE_NONE || weight <= 0.0) {
        return vec3(0.0);
    }
    float time = wind.clock;
#if WAVING_STYLE == 0
    time = floor(time * 12.0) / 12.0;
#endif
    vec2 along = wind.direction;
    vec2 across = vec2(-along.y, along.x);
    bool water = kind == WAVE_WATER || kind == WAVE_WATER_WHOLE;
    float push = water ? 1.0 : clamp(0.45 + 0.55 * wind.strength, 0.0, 2.0);
    bool canopy = kind == WAVE_LEAVES || kind == WAVE_HANGING;
    vec2 ground = canopy ? mod(vertexWorld.xz, 1024.0) : mod(floor(blockCenter.xz), 1024.0);
    float gust = water ? 0.0 : smoothstep(0.30, 0.80, WaveNoise(mod(ground - wind.drift, 1024.0) / 16.0));
    float amplitude = float(WAVING_STRENGTH) * wind.amplitude * push * (0.80 + 0.45 * gust);
    vec3 offset;
    if (canopy) {
        vec3 p = mod(vertexWorld, 1024.0);
        float sway = sin(6.283185 * 0.35 * time + 3.141593 * WaveNoise(p.xz / 16.0) + 0.15 * p.y);
        float a = sin(6.283185 * 0.80 * time + dot(p, vec3(1.7, 1.1, 1.3)));
        float b = sin(6.283185 * 0.65 * time + dot(p, vec3(-1.2, 1.9, 0.8)));
        vec2 move = along * (0.10 * (0.3 + 0.7 * sway) + 0.012 * a) + across * (0.006 * b);
        offset = vec3(move.x, 0.008 * b, move.y) * amplitude;
    } else {
        float jitter = 6.283185 * (0.6 * WaveNoise(ground / 5.0) + 0.4 * WaveHash(ground));
        float speed = water ? 0.30 : 0.55;
        float rise = kind == WAVE_WHOLE || kind == WAVE_WATER_WHOLE ? 0.9 * vertexWorld.y : 0.0;
        float swing = sin(6.283185 * speed * time + jitter - rise);
        float side = sin(6.283185 * (water ? 0.20 : 0.75) * time + jitter * 1.7 - rise);
        float lean = water ? 0.0 : (0.15 + 0.30 * gust) * wind.strength;
        float size = water ? (kind == WAVE_WATER ? 0.10 : 0.06) : (kind == WAVE_WHOLE ? 0.04 : 0.12);
        vec2 sway = (along * (lean + swing) + across * (0.3 * side)) * (size * amplitude * weight);
        offset = vec3(sway.x, -0.6 * dot(sway, sway), sway.y);
#ifdef WAVING_TOUCH
        vec4 touch = WaveTouch(fromEye, kind, weight);
        offset = offset * (1.0 - 0.7 * touch.w) + touch.xyz;
#endif
    }
#if WAVING_STYLE == 0
    offset = floor(offset * 32.0 + 0.5) / 32.0;
#endif
    return offset;
}

#endif
