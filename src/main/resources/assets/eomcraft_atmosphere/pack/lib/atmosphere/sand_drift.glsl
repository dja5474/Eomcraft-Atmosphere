#ifndef SAND_DRIFT_GLSL
#define SAND_DRIFT_GLSL

#include "/lib/common/hash.glsl"
#include "/lib/common/wind_source.glsl"
#include "/lib/atmosphere/dust_event.glsl"
#include "/lib/atmosphere/sandstorm.glsl"

uniform sampler2D dustDrift;

const float DRIFT_CELL = 6.0;
const float DRIFT_WRAP = 1536.0;
const float DRIFT_PERIOD = 1.6;
const float DRIFT_REACH = 40.0;
const int DRIFT_SLOTS = 2;

float SandDriftAmount(TraceWind wind, float skyLight, float distance) {
    float windy = smoothstep(0.7, 1.6, wind.strength);
    float dust = max(DustAmount(), StormAmount());
    float amount = (0.25 * windy + 0.75 * dust) * float(DESERT_DUST_DRIFT) * 0.01;
    return amount * smoothstep(0.80, 0.95, skyLight) * (1.0 - smoothstep(24.0, DRIFT_REACH, distance));
}

float SandDrift(vec2 world, TraceWind wind, float amount) {
    ivec2 grid = ivec2(floor(world * 16.0));
    vec2 texel = (vec2(grid) + 0.5) / 16.0;
    ivec2 home = ivec2(floor(texel / DRIFT_CELL));
    vec2 dir = wind.direction;
    bool xMajor = abs(dir.x) >= abs(dir.y);
    float major = xMajor ? dir.x : dir.y;
    float slope = (xMajor ? dir.y : dir.x) / major;
    float travel = min(1.5 + wind.strength, 3.0) * DRIFT_PERIOD;
    float dither = Bayer4(grid);
    float cover = 0.0;
    for (int k = 0; k < 9; k++) {
        ivec2 cell = home + ivec2(k % 3 - 1, k / 3 - 1);
        ivec2 key = cell & 255;
        for (int slot = 0; slot < DRIFT_SLOTS; slot++) {
            float phase = wind.clock / DRIFT_PERIOD + HashUnit(HashBits(ivec3(key, slot + 16)));
            float life = floor(phase);
            float age = phase - life;
            uint h = HashBits(ivec3(key, slot + 16 + 8 * ((int(life) & 0xFFFF) + 1)));
            if (float(h & 255u) >= 256.0 * amount) {
                continue;
            }
            vec2 anchor = (vec2(cell) + vec2(uvec2(h >> 8u, h >> 16u) & 255u) / 256.0) * DRIFT_CELL;
            vec2 rel = texel - anchor - dir * (travel * (age - 0.5));
            float along = xMajor ? rel.x : rel.y;
            float across = (xMajor ? rel.y : rel.x) - along * slope;
            int col = 63 + int(floor(along * sign(major) * 16.0 + 0.5));
            int row = 2 + int(floor(across * 16.0 + 0.5));
            if (col < 0 || col > 63 || row < 0 || row > 4) {
                continue;
            }
            if (float(63 - col) > 64.0 * smoothstep(0.0, 0.3, age) || dither > 1.0 - smoothstep(0.65, 1.0, age)) {
                continue;
            }
            int variant = int(h >> 24u) & 3;
            cover = max(cover, texelFetch(dustDrift, ivec2(col, variant * 5 + 4 - row), 0).r);
        }
    }
    return cover;
}

#endif
