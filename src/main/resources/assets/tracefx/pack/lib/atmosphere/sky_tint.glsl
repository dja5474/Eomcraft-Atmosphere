#ifndef SKY_TINT_GLSL
#define SKY_TINT_GLSL

#include "/lib/common/sun_path.glsl"
#include "/lib/atmosphere/sandstorm.glsl"

#ifdef SKY_BIOME_TINT
vec3 SkyBiomeTint() {
    float day = smoothstep(-0.18, 0.16, SunPathSun().y);
    return mix(vec3(1.0), AirBiomeTint(), day);
}
#endif

float SkyTintHaze() {
#ifdef SKY_BIOME_TINT
    vec3 tint = SkyBiomeTint();
    return clamp(tint.r + tint.g - 2.0 * tint.b, 0.0, 1.0);
#else
    return 0.0;
#endif
}

uniform float skyWeatherShown;

float SkyWeatherShown() {
    return skyWeatherShown;
}

vec3 SkyWeather(vec3 sky) {
    const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
#ifdef WEATHER_SANDSTORM
    float storm = StormAmount() * SkyWeatherShown();
    if (storm > 0.0) {
        vec3 ochre = StormOchre();
        sky = mix(sky, ochre * (dot(sky, luma) / max(dot(ochre, luma), 1.0e-3)), 0.7 * storm);
    }
#endif
#ifdef WEATHER_BLIZZARD
    float blizzard = BlizzardAmount() * SkyWeatherShown();
    if (blizzard > 0.0) {
        sky = mix(sky, vec3(dot(sky, luma)) * vec3(0.90, 0.94, 1.00) + 0.06, 0.6 * blizzard);
    }
#endif
    return sky;
}

#ifdef CINEMATIC_LIGHT
vec3 CinematicSkyGlow(vec3 rayDirection) {
    vec3 sunDir = SunPathSun();
    float elevation = sunDir.y;
    float towardSun = max(dot(rayDirection, sunDir), 0.0);
    float scatter = 0.6 * pow(towardSun, 4.0) + 0.4 * pow(towardSun, 12.0);
    float low = 1.0 - smoothstep(0.12, 0.60, rayDirection.y);
    float shown = clamp((elevation + 0.0625) / 0.125, 0.0, 1.0) * smoothstep(-0.05, 0.12, elevation)
                * (1.0 - 0.8 * rainStrength);
    return vec3(1.00, 0.70, 0.40) * (0.30 * float(CINEMATIC_STRENGTH) * scatter * shown * low);
}
#endif

#endif
