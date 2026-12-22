#ifndef WATER_GLSL
#define WATER_GLSL

#include "/lib/common/sun_path.glsl"

float WaterGlobalDaylight(vec3 sunDirection, vec3 worldUp) {
    return smoothstep(-0.05, 0.18,
                      dot(normalize(sunDirection), normalize(worldUp)));
}

float SunElevation(vec3 sunDirection, vec3 worldUp) {
    return dot(normalize(sunDirection), normalize(worldUp));
}

float SunVisibility(float elevation) {
    return clamp((elevation + 0.0625) / 0.125, 0.0, 1.0);
}

float SunVisibility(vec3 sunDirection, vec3 worldUp) {
    return SunVisibility(SunElevation(sunDirection, worldUp));
}

vec3 HorizonColor(vec3 sunDirection, vec3 worldUp) {
    float elevation = SunElevation(sunDirection, worldUp);
    vec3 day = vec3(0.70, 0.80, 0.94);
    vec3 dusk = vec3(0.97, 0.70, 0.54);
    vec3 night = vec3(0.035, 0.048, 0.090);

    vec3 warm = mix(dusk, day, smoothstep(0.06, 0.34, elevation));
    return mix(night, warm, smoothstep(-0.20, 0.05, elevation));
}

float WaterSkyExposure(float skyLight) {
    return smoothstep(0.45, 0.88, clamp(skyLight, 0.0, 1.0));
}

float WaterLocalExposure(float skyLight, vec3 sampledLight) {
    float lightLuminance = dot(max(sampledLight, vec3(0.0)),
                               vec3(0.2126, 0.7152, 0.0722));
    float illuminated = smoothstep(0.30, 0.70, lightLuminance);
    return min(WaterSkyExposure(skyLight), illuminated);
}

const vec3 waterDeepDayColor = vec3(0.024, 0.10, 0.17);
const vec3 waterDeepNightColor = vec3(0.04, 0.26, 0.36);

vec3 WaterDeepColor(float localDaylight) {
    return mix(waterDeepNightColor, waterDeepDayColor, localDaylight);
}

const vec3 waterColumnNightColor = vec3(0.030, 0.066, 0.170);

const vec3 waterEyeGlowColor = vec3(0.18, 0.40, 1.00);

vec3 WaterColumnExtinction(float thickness, float daylight) {
    float strength = clamp(float(WATER_ABSORPTION), 0.0, 1.0) * 0.80;
    vec3 spectral = exp(-thickness * strength * vec3(1.00, 0.42, 0.26));
    float neutral = exp(-thickness * strength * 0.53);
    return mix(vec3(neutral), spectral, clamp(daylight, 0.0, 1.0));
}

float UnderwaterEyeDaylight(float globalDaylight, ivec2 eyeBrightness) {
    float eyeSky = clamp(float(eyeBrightness.y) / 240.0, 0.0, 1.0);
    float eyeBlock = clamp(float(eyeBrightness.x) / 240.0, 0.0, 1.0);
    return globalDaylight * min(WaterSkyExposure(eyeSky), smoothstep(0.30, 0.70, max(eyeSky, eyeBlock)));
}

vec3 UnderwaterExtinction(float radius, float globalDaylight) {
#ifdef WATER_SECOND_FOG
    return WaterColumnExtinction(radius * mix(1.0, 0.3, float(UNDERWATER_CLARITY) * 0.01), globalDaylight);
#else
    return vec3(1.0);
#endif
}

float UnderwaterFogAmount(float radius, float localDaylight) {
    float clarity = float(UNDERWATER_CLARITY) * 0.01;
    float density = float(UNDERWATER_FOG_DENSITY) * 0.60
                  * mix(2.60, 0.50, localDaylight) * mix(1.0, 0.55, clarity);
    float fog = 1.0 - exp(-radius * density);
    fog = max(fog, mix(0.32, 0.14, clarity) * (1.0 - localDaylight));
    return clamp(fog, 0.0, 1.0);
}

vec3 PackWaterDepth24(float depth) {
    vec3 encoded = fract(depth * vec3(1.0, 255.0, 65025.0));
    encoded -= encoded.yzz * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0);
    return encoded;
}

float UnpackWaterDepth24(vec3 encoded) {
    return dot(encoded, vec3(1.0, 1.0 / 255.0, 1.0 / 65025.0));
}

vec4 EncodeWaterDescriptor(float localExposure, float topFace,
                                float waterMask, float surfaceDepth) {
    if (waterMask <= 0.5) {
        return vec4(0.0);
    }
    float metadata = topFace > 0.5
                   ? 0.5 + 0.5 * clamp(localExposure, 0.0, 1.0)
                   : 0.25;
    return vec4(PackWaterDepth24(surfaceDepth), metadata);
}

bool HasWaterDescriptor(vec4 descriptor) {
    return descriptor.a > 0.125;
}

bool IsWaterSurface(vec4 descriptor) {
    return descriptor.a > 0.49;
}

float WaterDescriptorExposure(vec4 descriptor) {
    return IsWaterSurface(descriptor)
         ? clamp((descriptor.a - 0.5) * 2.0, 0.0, 1.0)
         : 0.0;
}

float WaterDescriptorDepth(vec4 descriptor) {
    return UnpackWaterDepth24(descriptor.rgb);
}

#endif
