#ifndef WATER_ANIME_GLSL
#define WATER_ANIME_GLSL

// Based on WaterFloor from stylized-components by Christian Ortiz under the MIT license, see
// THIRD-PARTY-LICENSES.txt.

const float ANIME_WATER_SCALE = 0.42 * float(WATER_CELL_DENSITY);
const float ANIME_WATER_CELL_SPEED = 0.551524;
const float ANIME_WATER_CELL_PERIOD = 36.0;
const float ANIME_WATER_NOISE_PERIOD = 33.0;
const vec2 ANIME_WATER_DRIFT = vec2(0.04, -0.12);
const float ANIME_WATER_SMOOTHNESS = 0.46;
const float ANIME_WATER_BAND = 0.040;
const float ANIME_WATER_LINE = 0.095;
const float ANIME_WATER_EDGE_SOFTNESS = 0.012;
const float ANIME_WATER_NOISE_SCALE = 0.87;
const float ANIME_WATER_NOISE_SPEED = 0.11;
const float ANIME_WATER_DISTORT = 0.26;
const float ANIME_WATER_MID_POS = 0.31;

vec2 AnimeWaterHash2(vec2 p) {
    p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
    return fract(sin(p) * 43758.5453);
}

float AnimeWaterSmin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * h * k / 6.0;
}

float AnimeWaterValueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    i = mod(i, ANIME_WATER_NOISE_PERIOD);
    float a = AnimeWaterHash2(i).x;
    float b = AnimeWaterHash2(mod(i + vec2(1.0, 0.0), ANIME_WATER_NOISE_PERIOD)).x;
    float c = AnimeWaterHash2(mod(i + vec2(0.0, 1.0), ANIME_WATER_NOISE_PERIOD)).x;
    float d = AnimeWaterHash2(mod(i + vec2(1.0, 1.0), ANIME_WATER_NOISE_PERIOD)).x;
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float AnimeWaterFbm(vec2 p) {
    return 0.5 * AnimeWaterValueNoise(p) + 0.25 * AnimeWaterValueNoise(p * 2.0);
}

float AnimeWaterVoronoiEdge(vec2 p, float time, out vec2 toPoint, out vec2 cellId) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    float f1 = 8.0;
    float sf1 = 8.0;
    toPoint = vec2(0.0);
    cellId = vec2(0.0);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 n = vec2(float(x), float(y));
            vec2 id = mod(i + n, ANIME_WATER_CELL_PERIOD);
            vec2 point = 0.5 + 0.5 * sin(time * ANIME_WATER_CELL_SPEED + 6.2831 * AnimeWaterHash2(id));
            vec2 offset = n + point - f;
            float d = length(offset);
            if (d < f1) {
                f1 = d;
                toPoint = offset;
                cellId = id;
            }
            sf1 = AnimeWaterSmin(sf1, d, ANIME_WATER_SMOOTHNESS);
        }
    }
    return f1 - sf1;
}

void AnimeWaterPalette(float daylight, out vec3 deep, out vec3 middle, out vec3 highlight) {
    deep = mix(vec3(0.020, 0.075, 0.150), vec3(0.120, 0.520, 0.740), daylight);
    middle = mix(vec3(0.040, 0.180, 0.280), vec3(0.300, 0.690, 0.870), daylight);
    highlight = mix(vec3(0.300, 0.820, 0.860), vec3(0.930, 0.985, 1.000), daylight);
}

vec3 AnimeWaterRamp(float t, float daylight) {
    vec3 deep, middle, highlight;
    AnimeWaterPalette(daylight, deep, middle, highlight);
    float lower = clamp(t / ANIME_WATER_MID_POS, 0.0, 1.0);
    float upper = clamp((t - ANIME_WATER_MID_POS) / (1.0 - ANIME_WATER_MID_POS), 0.0, 1.0);
    return t < ANIME_WATER_MID_POS ? mix(deep, middle, lower) : mix(middle, highlight, upper);
}

vec3 AnimeWaterBiomeTint(vec3 vertexColor, float light) {
    return WaterBiomeTint(vertexColor, light);
}

float AnimeWaterStreak(vec3 texel, vec3 average) {
    const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
    float mean = max(dot(average, luma), 0.02);
    return smoothstep(mean * 1.06, mean * 1.20, dot(texel, luma));
}

float AnimeWaterStreakShown(float light) {
    return mix(0.25, 1.0, smoothstep(0.10, 0.55, light)) * float(WATER_FLOW_STREAKS);
}

vec4 AnimeWaterTop(vec3 worldPos, float time, float footprint, float flowness,
                   vec3 texel, vec3 textureAverage, float fresnel,
                   float daylight, float sunGlint, float light) {
    float cellsPerPixel = footprint * ANIME_WATER_SCALE;
    float detail = 1.0 - smoothstep(0.10, 0.30, cellsPerPixel);
    const float stillCells = float(WATER_CELLS_STILL);
    float cel = 0.16;
    vec2 toPoint = vec2(0.0);
    vec2 cellId = vec2(0.0);
    if (detail > 0.0 && flowness < 1.0 && stillCells > 0.0) {
        float cellTime = time * float(WATER_CELL_SPEED);
        vec2 p = worldPos.xz * ANIME_WATER_SCALE;
        vec2 noiseUV = p * ANIME_WATER_NOISE_SCALE + vec2(cellTime * ANIME_WATER_NOISE_SPEED, 0.0);
        vec2 distort = vec2(AnimeWaterFbm(noiseUV) - 0.375) * ANIME_WATER_DISTORT;
        vec2 uv = p + ANIME_WATER_DRIFT * cellTime + distort;
        float edge = AnimeWaterVoronoiEdge(uv, cellTime, toPoint, cellId);
        float softness = max(ANIME_WATER_EDGE_SOFTNESS, cellsPerPixel * 0.7);
        float band = smoothstep(ANIME_WATER_BAND - softness, ANIME_WATER_BAND + softness, edge);
        float line = smoothstep(ANIME_WATER_LINE - softness, ANIME_WATER_LINE + softness, edge);
        cel = ANIME_WATER_MID_POS * band + (1.0 - ANIME_WATER_MID_POS) * line;
    }
    float still = mix(0.16, cel, detail * stillCells);

    float streak = AnimeWaterStreak(texel, textureAverage) * AnimeWaterStreakShown(light);
    float flowT = mix(0.16, 0.16 + 0.45 * streak, detail);
    float t = mix(still, flowT, clamp(flowness, 0.0, 1.0));

    vec4 result = vec4(AnimeWaterRamp(t, daylight), mix(mix(0.32, 0.55, fresnel), 0.90, t));

    float sparkleCell = AnimeWaterHash2(cellId + 17.0).y;
    if (sunGlint > 0.0 && sparkleCell > 0.55 && detail > 0.0 && flowness < 1.0 && stillCells > 0.0) {
        vec2 a = abs(toPoint) / 0.16;
        float star = 1.0 - smoothstep(0.0, 1.0, a.x * a.y * 6.0 + (a.x + a.y) * 0.30);
        float twinkle = pow(max(sin(time * 1.900664 + sparkleCell * 40.0), 0.0), 6.0);
        float sparkle = star * twinkle * sunGlint * detail * (1.0 - flowness) * stillCells;
        vec3 deep, middle, highlight;
        AnimeWaterPalette(daylight, deep, middle, highlight);
        result.rgb = mix(result.rgb, highlight * 1.35, clamp(sparkle, 0.0, 1.0));
        result.a = max(result.a, sparkle);
    }
    return result;
}

vec4 AnimeWaterSide(vec3 texel, vec3 textureAverage, float daylight, float light) {
    float streak = AnimeWaterStreak(texel, textureAverage) * AnimeWaterStreakShown(light);
    float t = 0.30 + 0.70 * streak;
    return vec4(AnimeWaterRamp(t, daylight), mix(0.50, 0.92, streak));
}

vec4 AnimeWaterShore(float shoreDistance, vec3 worldPos, float time, float daylight, float viewDistance) {
    float waver = 0.70 + 0.30 * sin(dot(worldPos.xz, vec2(1.7, 2.3)) + time * 1.600467)
                              * sin(dot(worldPos.xz, vec2(-2.9, 1.1)) - time * 1.099557);
    float width = 0.11 * waver;
    float line = 1.0 - smoothstep(width * 0.55, width, shoreDistance);
    float glow = exp(-shoreDistance / 0.45) * 0.35;
    float fade = 1.0 - smoothstep(40.0, 90.0, viewDistance);
    vec3 deep, middle, highlight;
    AnimeWaterPalette(daylight, deep, middle, highlight);
    vec3 color = mix(middle, highlight, line / max(max(line, glow), 1.0e-4));
    return vec4(color, clamp(max(line, glow), 0.0, 1.0) * fade);
}

vec4 AnimeWaterContact(vec2 wake, vec3 worldPos, float time, float daylight, float viewDistance, float blur) {
    float front = wake.x;
    float life = wake.y;
    if (front > 0.45 || life <= 0.0) {
        return vec4(0.0);
    }
    float waver = 0.70 + 0.30 * sin(dot(worldPos.xz, vec2(1.7, 2.3)) + time * 1.600467)
                              * sin(dot(worldPos.xz, vec2(-2.9, 1.1)) - time * 1.099557);
    float soft = max(0.010, blur);
    float strength = life * (2.0 - life);
    float core = 0.045 * waver * (0.55 + 0.45 * life);
    float line = (1.0 - smoothstep(core - soft, core + soft, abs(front))) * strength;
    float band = step(0.0, front) * (1.0 - smoothstep(core + 0.05 - soft, core + 0.05 + soft, front)) * 0.45 * strength;
    float fresh = smoothstep(0.80, 1.0, life);
    float beat = fract(time * 0.80);
    float ripple = (1.0 - smoothstep(0.012, 0.030 + soft, abs(front - 0.06 - 0.28 * beat)))
                 * (1.0 - beat) * (1.0 - beat) * fresh * 0.55;
    float wash = (1.0 - smoothstep(-soft, soft, front)) * 0.12 * life;
    float bright = max(line, ripple);
    float cover = max(bright, max(band, wash));
    float fade = 1.0 - smoothstep(40.0, 90.0, viewDistance);
    vec3 deep, middle, highlight;
    AnimeWaterPalette(daylight, deep, middle, highlight);
    vec3 color = mix(middle, highlight, bright / max(cover, 1.0e-4));
    return vec4(color, clamp(cover, 0.0, 1.0) * fade);
}

#endif
