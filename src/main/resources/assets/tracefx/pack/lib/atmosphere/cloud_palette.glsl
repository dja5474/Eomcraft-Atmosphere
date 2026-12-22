#ifndef CLOUD_PALETTE_GLSL
#define CLOUD_PALETTE_GLSL

#include "/lib/common/sun_path.glsl"

#include "/lib/atmosphere/atmosphere_art.glsl"
#if STYLE == 2
#include "/lib/atmosphere/mood_palette.glsl"
#endif

vec3 SunsetCloudColor(vec3 rayDirection) {
    vec3 sunDir = SunPathSun();
    float side = SunsetSide(rayDirection, sunDir);
    vec3 color = mix(vec3(0.38, 0.31, 0.54), vec3(0.96, 0.40, 0.46), smoothstep(0.10, 0.60, side));
    color = mix(color, vec3(1.00, 0.52, 0.20), smoothstep(0.55, 0.95, side));
    color = mix(color, vec3(0.66, 0.34, 0.60), smoothstep(0.25, 0.70, rayDirection.y) * 0.6);
    color *= mix(1.20, 0.80, smoothstep(0.0, 0.45, rayDirection.y));
    float towardSun = max(dot(rayDirection, sunDir), 0.0);
    color += vec3(1.00, 0.80, 0.45) * (0.45 * pow(towardSun, 6.0));
    return color * mix(0.40, 1.0, smoothstep(-0.16, 0.02, SunPathSun().y));
}

vec3 CloudZenithColor() {
    float elevation = SunPathSun().y;
    vec3 day = mix(vec3(0.24, 0.44, 0.88), skyColor, 0.45);
    vec3 zenith = mix(vec3(0.008, 0.014, 0.048), day, smoothstep(-0.18, 0.16, elevation));
    return mix(zenith, vec3(0.20, 0.23, 0.50), SunsetAmount(elevation));
}

float CloudSunsetAmount() {
    return SunsetAmount(SunPathSun().y) * (1.0 - rainStrength);
}

vec3 CloudBaseColor(vec3 rayDirection, float height) {
    float x = SunRampPosition(SunPathSun().y);
#if STYLE == 2
    vec3 cloudColor = mix(MoodRamp(MOOD_CLOUD_BOTTOM, x), MoodRamp(MOOD_CLOUD_TOP, x), height);
#else
    vec3 cloudColor = mix(AtmosphereRamp(RAMP_CLOUD_BOTTOM, x), AtmosphereRamp(RAMP_CLOUD_TOP, x), height);
#endif
    cloudColor = mix(cloudColor, SunsetCloudColor(rayDirection), CloudSunsetAmount());
    return mix(cloudColor, vec3(0.40, 0.43, 0.48), rainStrength * 0.60);
}

float CloudHorizonHaze(vec3 rayDirection, float distXZ) {
    float bound = max(far, 1.0e-6);
    float x = clamp((distXZ - bound * 0.45) / (bound * 0.90), 0.0, 1.0);
    return x * x * (3.0 - 2.0 * x) * (1.0 - smoothstep(0.02, 0.22, rayDirection.y)) * 0.92;
}

vec3 CloudHorizonBlend(vec3 color, vec3 rayDirection, float distXZ) {
    float haze = CloudHorizonHaze(rayDirection, distXZ);
    if (haze <= 0.0) {
        return color;
    }
    return mix(color, VisibleSkyColor(normalize(vec3(rayDirection.x, 0.04, rayDirection.z))), haze);
}

vec3 CloudSunRim(vec3 rayDirection) {
    float elevation = SunPathSun().y;
    float day = smoothstep(-0.18, 0.16, elevation);
    vec3 sunDir = SunPathSun();
    float towardSun = max(dot(rayDirection, sunDir), 0.0);
    vec3 rim = vec3(0.32, 0.20, 0.08) * pow(towardSun, 6.0) * SunVisibility(elevation) * day
             * (1.0 - rainStrength * 0.80);
#ifdef NIGHT_SKY
    vec3 moonDir = -SunPathSun();
    rim += vec3(0.16, 0.19, 0.28) * (pow(max(dot(rayDirection, moonDir), 0.0), 6.0)
         * smoothstep(-0.05, 0.12, -SunPathSun().y) * (1.0 - day)
         * MoonPhaseLight() * (1.0 - rainStrength * 0.80));
#endif
    return rim;
}

#endif
