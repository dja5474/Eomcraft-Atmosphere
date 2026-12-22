#ifndef WATER_TEXTURE_GLSL
#define WATER_TEXTURE_GLSL

#include "/lib/common/sun_path.glsl"

#include "/lib/water/water_constants.glsl"

const mat2 WATER_OCTAVE_ROT_MED = mat2( 0.91309, 0.40776, -0.40776, 0.91309);
const mat2 WATER_OCTAVE_ROT_SMALL = mat2( 0.85252, -0.52269, 0.52269, 0.85252);
const mat2 WATER_OCTAVE_ROT_BIG = mat2( 0.97367, -0.22798, 0.22798, 0.97367);
const mat2 WATER_OCTAVE_ROT_HUGE = mat2( 0.60582, 0.79558, -0.79558, 0.60582);

const float WATER_NOISE_SCALE = 0.089;

float WaterTextureFilterFade(float worldFootprint) {
    float frequency = max(0.055, WATER_NOISE_SCALE);
    float filterWidth = max(worldFootprint, 0.0) * frequency;
    return 1.0 - smoothstep(0.65, 1.75, filterWidth);
}

vec2 WaterNoiseWind(float time) {
    float speedScale = waterNormalSpeed / 0.05;
    return (vec2(0.011944, -0.041111) * time + waterFlow * 0.30) * speedScale;
}

vec2 WaterNoiseBump(vec3 worldPosition, float time) {
    float sizeScale = max(waterNormalScale, 1.0e-4) / 0.04;
    vec2 flow = waterFlow;
    vec2 wind = WaterNoiseWind(time);
    vec2 base = WATER_NOISE_SCALE * sizeScale
              * (worldPosition.xz + flow * time * 0.156055);

    vec2 detail = texture(waterNoiseTexture, WATER_OCTAVE_ROT_MED * base + wind).rg - 0.5;
    vec2 ripple = texture(waterNoiseTexture, WATER_OCTAVE_ROT_SMALL * (base * 3.40) - wind * 2.2).rg - 0.5;
    vec2 swell = texture(waterNoiseTexture, WATER_OCTAVE_ROT_BIG * (base * 0.27) - wind * 0.55).rg - 0.5;
    vec2 broad = texture(waterNoiseTexture, WATER_OCTAVE_ROT_HUGE * (base * 0.070) - wind * 0.10).rg - 0.5;
    return detail * 1.41 + ripple * 0.44 + swell * 2.19 + broad * 2.19;
}

vec3 WaterTextureNormalFromBump(
    vec2 rawBump,
    float worldFootprint,
    float skyLight,
    float fresnel
) {
    vec2 bump = rawBump;
    bump *= mix(6.00, 1.82, pow(clamp(fresnel, 0.0, 1.0), 1.30));
    bump *= 0.017 + 0.032 * min(skyLight * 1.07, 1.0);
    float aliasFade = 1.0 - smoothstep(0.080, 0.280, worldFootprint * 0.08);
    bump *= waterNormalStrength * aliasFade;

    float height = sqrt(max(1.0 - dot(bump, bump), 0.0));
    return normalize(vec3(bump.x, max(height, 0.05), bump.y));
}

float WaterNormalWaveSignal(vec3 textureNormal) {
    float directionalSlope = dot(textureNormal.xz, vec2(-0.72, 0.69));
    float waveStrength = clamp(waterWaveStrength, 0.0, 1.0);
    float waveGain = mix(1.85, 3.80, waveStrength);
    float rawSignal = clamp(0.5 + directionalSlope * waveGain, 0.0, 1.0);
    return smoothstep(0.16, 0.84, rawSignal);
}

vec3 WaterColorRamp(float t, float globalDaylight) {
    float midpoint = clamp(waterRampMidpoint, 0.01, 0.99);
    float lower = clamp(t / midpoint, 0.0, 1.0);
    float upper = clamp((t - midpoint) / max(1.0 - midpoint, 0.01), 0.0, 1.0);
    float upperSegment = step(midpoint, t);
    vec3 dayDeep = waterDayDeepColor;
    vec3 dayCrest = waterDayCrestColor;
    vec3 dayMid = mix(dayDeep, dayCrest, 0.35);
    float nightAmount = (1.0 - globalDaylight)
                      * clamp(float(WATER_SURFACE_CYAN), 0.0, 1.0);
    vec3 deep = mix(dayDeep, vec3(0.025, 0.16, 0.22), nightAmount);
    vec3 middle = mix(dayMid, vec3(0.08, 0.48, 0.60), nightAmount);
    vec3 crest = mix(dayCrest, waterNightColor, nightAmount);
    return mix(mix(deep, middle, lower), mix(middle, crest, upper), upperSegment);
}

vec3 ApplyWaterTexture(vec3 baseColor, vec3 worldPosition,
                            float textureTime,
                            float footprint, float topFace, vec2 worldXZDdx,
                            vec2 worldXZDdy, float localDaylight,
                            float globalDaylight, float skyLight) {
#ifndef WATER_SURFACE
    return baseColor;
#else
    float horizontal = smoothstep(0.40, 0.60, topFace);
    if (horizontal <= 0.0) {
        return baseColor;
    }
    vec2 worldXZ = worldPosition.xz;
    float worldFootprint = max(footprint,
                               max(length(worldXZDdx), length(worldXZDdy)));
    float textureFilterFade = WaterTextureFilterFade(worldFootprint);
    vec3 viewDir = normalize(worldPosition - cameraPosition);
    float geoFresnel = clamp(1.0 - max(-viewDir.y, 0.0), 0.0, 1.0);
    vec2 rawBump = WaterNoiseBump(worldPosition, textureTime);
    vec3 textureNormal = WaterTextureNormalFromBump(
        rawBump, worldFootprint, skyLight, geoFresnel);
    float waveSignal = WaterNormalWaveSignal(textureNormal);
    waveSignal = mix(0.5, waveSignal, textureFilterFade);
    float waveStrength = clamp(waterWaveStrength, 0.0, 1.0);
    vec3 sunDirection = SunPathSun();
    float wrapLight = clamp(dot(textureNormal, sunDirection) * 0.70 + 0.40,
                            0.28, 1.28);
    float facing = max(dot(textureNormal, -viewDir), 0.0);
    float slopeCatch = pow(1.0 - facing, 2.4);
    float trough = smoothstep(1.0, 0.78, textureNormal.y);

    float tintSignal = mix(0.55, waveSignal, 0.48);
    vec3 tealNight = vec3(0.07, 0.36, 0.44);
    vec3 tealDay = vec3(0.14, 0.56, 0.60);
    vec3 teal = mix(tealNight, tealDay, globalDaylight);
    vec3 waterTint = mix(teal * 0.72, teal, clamp(tintSignal, 0.0, 1.0));
    float tintAmount = clamp(0.12 + float(WATER_TINT) * 0.30
                             + waveStrength * 0.08, 0.0, 0.48);
    vec3 patternedColor = mix(teal, waterTint, tintAmount);

    float swell = clamp(rawBump.x * 0.72 + rawBump.y * 0.48, -1.2, 1.2);
    swell *= mix(0.70, 1.45, waveStrength) * textureFilterFade;
    patternedColor *= 1.0 + swell * 0.36;
    patternedColor += teal * max(swell, 0.0) * 0.18;
    patternedColor *= 1.0 - max(-swell, 0.0) * 0.20;

    patternedColor *= mix(0.86, 1.16, wrapLight);
    patternedColor *= mix(1.0, 0.88, trough * (0.40 + waveStrength * 0.45));
    patternedColor += mix(vec3(0.05, 0.14, 0.20),
                          vec3(0.22, 0.40, 0.44), globalDaylight)
                    * slopeCatch * (0.12 + waveStrength * 0.28);

    float shine = clamp(waterShine, 0.0, 1.0);

    vec3 halfDir = normalize(sunDirection - viewDir);
    float NdotH = max(dot(textureNormal, halfDir), 0.0);
    float specular = pow(NdotH, 42.0) * shine
                   * mix(0.22, 0.80, localDaylight);
    vec3 sunGlint = mix(vec3(0.70, 0.92, 1.00),
                        vec3(1.00, 0.99, 0.94), globalDaylight) * specular;
    patternedColor += sunGlint;

    float distanceFade = 1.0 - pow(
        clamp(length(worldXZ - cameraPosition.xz) / waterPatternFadeDistance,
              0.0, 1.0), waterPatternFadeStrength);
    vec3 color = mix(baseColor, patternedColor, distanceFade * horizontal);
    return color;
#endif
}

#endif
