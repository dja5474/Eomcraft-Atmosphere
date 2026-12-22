#ifndef NIGHT_MIST_GLSL
#define NIGHT_MIST_GLSL

#include "/lib/common/hash.glsl"
#include "/lib/common/wind_source.glsl"
#include "/lib/atmosphere/haze_light.glsl"

uniform float airBiomeDark;
uniform float mistFloor;

const float MIST_WRAP = 1536.0;

float NightMistAmount() {
    float dark = max(clamp(airBiomeDark, 0.0, 1.0), clamp(airBiomeSwamp, 0.0, 1.0));
    float deep = clamp(airBiomeDark - 1.0, 0.0, 1.0);
    float night = IsOverworldSky() ? 1.0 - smoothstep(-0.12, 0.10, SunPathSun().y) : 0.0;
    float open = night * (0.45 + 0.55 * dark) * (1.0 - 0.6 * rainStrength);
    return 0.01 * float(NIGHT_MIST) * max(open, deep);
}

float MistNoise(vec2 p) {
    vec2 cell = floor(p);
    vec2 f = p - cell;
    f = f * f * (3.0 - 2.0 * f);
    ivec2 c = ivec2(cell);
    float a = HashUnit(HashBits(ivec3(c, 7)));
    float b = HashUnit(HashBits(ivec3(c + ivec2(1, 0), 7)));
    float d = HashUnit(HashBits(ivec3(c + ivec2(0, 1), 7)));
    float e = HashUnit(HashBits(ivec3(c + ivec2(1, 1), 7)));
    return mix(mix(a, b, f.x), mix(d, e, f.x), f.y);
}

vec3 ApplyNightMist(vec3 color, ScenePixel sp, float reach) {
    float mist = NightMistAmount();
    if (mist <= 0.0 || isEyeInWater != 0) {
        return color;
    }
    float span = min(reach, HAZE_SKY_REACH);
    float y0 = gbufferModelViewInverse[3].y + cameraPosition.y;
    float depth = AirLayerDepth(y0, y0 + sp.direction.y * span, span, mistFloor, 3.0);
    TraceWind wind = GetTraceWind(frameTimeCounter, rainStrength, thunderStrength);
    vec2 spot = mod(sp.direction.xz * min(span, 18.0) + cameraPosition.xz - 0.4 * wind.drift, MIST_WRAP);
    depth *= 0.45 + 1.1 * MistNoise(spot / 12.0);
    vec3 tint = HazeLight(sp.direction, 0.30) * vec3(0.80, 0.86, 0.90);
    return mix(color, tint, 1.0 - exp(-0.02 * mist * depth));
}

#endif
