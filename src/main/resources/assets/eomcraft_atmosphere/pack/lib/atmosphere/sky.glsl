#ifndef SKY_GLSL
#define SKY_GLSL

#include "/lib/atmosphere/sandstorm.glsl"
#include "/lib/atmosphere/atmosphere_art.glsl"
#include "/lib/common/sun_path.glsl"
#include "/lib/atmosphere/sky_tint.glsl"

#ifdef NIGHT_SKY
uniform int moonPhase;
#endif

#if STYLE == 2
#include "/lib/atmosphere/mood_palette.glsl"
#endif

#if defined BLOOD_MOON && defined NIGHT_SKY
#include "/lib/common/overworld.glsl"
#include "/lib/common/world_time.glsl"

float BloodMoon() {
    if (moonPhase != 0 || (worldDay / 8) % 2 == 0 || !IsOverworldSky()) {
        return 0.0;
    }
    return 1.0 - smoothstep(-0.12, 0.08, SunPathSun().y);
}
#endif

const float SKY_FOG_HEIGHT = 0.04;

float SkyLift(float height) {
    float low = 1.0 - clamp(height, 0.0, 1.0);
    return 1.0 - low * low;
}

float SunsetAmount(float elevation) {
#if SKY_VIVID_SUNSET > 0
    float hi = max(skyColor.r, max(skyColor.g, skyColor.b));
    float lo = min(skyColor.r, min(skyColor.g, skyColor.b));
    float clear = smoothstep(0.12, 0.35, (hi - lo) / max(hi, 1.0e-3));
    return float(SKY_VIVID_SUNSET) * 0.01 * clear
         * smoothstep(-0.20, -0.02, elevation) * (1.0 - smoothstep(0.10, 0.32, elevation));
#else
    return 0.0;
#endif
}

float MoonPhaseLight() {
#ifdef NIGHT_SKY
    return abs(float(moonPhase) - 4.0) / 4.0;
#else
    return 1.0;
#endif
}

float SunsetSide(vec3 rayDirection, vec3 sunDir) {
    float lr = length(rayDirection.xz);
    float ls = length(sunDir.xz);
    if (lr < 1.0e-4 || ls < 1.0e-4) {
        return 0.5;
    }
    return dot(rayDirection.xz / lr, sunDir.xz / ls) * 0.5 + 0.5;
}

vec3 SunsetSky(vec3 rayDirection, vec3 sunDir, float elevation, float height) {
    float side = SunsetSide(rayDirection, sunDir);
    float sunSide = side * side;
    float h = clamp(height, 0.0, 1.0);
    vec3 horizon = mix(vec3(0.66, 0.46, 0.60), vec3(1.00, 0.66, 0.26), sunSide);
    vec3 band = mix(vec3(0.58, 0.40, 0.62), vec3(1.00, 0.40, 0.16), sunSide);
    vec3 high = mix(vec3(0.36, 0.30, 0.58), vec3(0.90, 0.36, 0.44), sunSide * side);
    vec3 zenith = vec3(0.20, 0.23, 0.50);
    vec3 color = mix(horizon, band, smoothstep(0.0, 0.08, h));
    color = mix(color, high, smoothstep(0.05, 0.28, h));
    color = mix(color, zenith, smoothstep(0.22, 0.80, h));
    float towardSun = max(dot(rayDirection, sunDir), 0.0);
    color += vec3(1.00, 0.74, 0.38) * (0.55 * pow(towardSun, 10.0)
                                       + 0.25 * pow(towardSun, 3.0) * (1.0 - smoothstep(0.0, 0.3, rayDirection.y)));
    return color * mix(0.40, 1.0, smoothstep(-0.16, 0.02, elevation));
}

#if STYLE == 2
vec3 MoodSky(vec3 sky, float height, float elevation) {
    float x = SunRampPosition(elevation);
    vec3 tone = mix(MoodRamp(MOOD_SKY_HORIZON, x), MoodRamp(MOOD_SKY_ZENITH, x), SkyLift(height));
    return mix(tone, MoodTone(sky, tone), 0.5);
}
#endif

vec3 SkyGradient(vec3 rayDirection, float height) {
    float elevation = SunPathSun().y;
    float day = smoothstep(-0.18, 0.16, elevation);
    float dusk = (1.0 - smoothstep(0.04, 0.34, abs(elevation))) * day;

    vec3 dayZenith = mix(vec3(0.24, 0.44, 0.88), skyColor, 0.45);
    vec3 dayHorizon = mix(fogColor, skyColor, 0.18) * vec3(0.94, 1.0, 1.0);
    vec3 nightZenith = vec3(0.008, 0.014, 0.048);
    vec3 nightHorizon = mix(fogColor * vec3(0.22, 0.28, 0.42),
                            vec3(0.035, 0.048, 0.090), 0.70);

    vec3 zenith = mix(nightZenith, dayZenith, day);
    vec3 horizon = mix(nightHorizon, dayHorizon, day);
    horizon = mix(horizon, vec3(0.97, 0.58, 0.38), dusk * 0.55);

    vec3 gradient = mix(horizon, zenith, SkyLift(height));

    vec3 sunDir = SunPathSun();
    float towardSun = max(dot(rayDirection, sunDir), 0.0);
    float sunVisibility = SunVisibility(elevation);
    float sunPow4 = towardSun * towardSun;
    sunPow4 *= sunPow4;
    float sunPow5 = sunPow4 * towardSun;
    float sunPow10 = sunPow5 * sunPow5;
    float corona = sunPow10 * sunPow10 * sunPow4 * sunPow4 * sunVisibility;
    float duskVeil = sunPow10 * sunVisibility
                   * (1.0 - smoothstep(0.08, 0.42, elevation));
    gradient = mix(gradient, vec3(1.00, 0.80, 0.55), corona * 0.22);
    gradient = mix(gradient, vec3(1.00, 0.64, 0.42), duskVeil * 0.18);
    gradient += vec3(1.00, 0.82, 0.62) * (0.20 * sunPow5 * sunVisibility
                                          * smoothstep(-0.10, 0.10, elevation) * (1.0 - SkyLift(rayDirection.y)));
#ifdef CINEMATIC_LIGHT
    gradient += CinematicSkyGlow(rayDirection);
#endif
#if SKY_VIVID_SUNSET > 0
    float sunset = SunsetAmount(elevation);
    if (sunset > 0.0) {
        gradient = mix(gradient, SunsetSky(rayDirection, sunDir, elevation, height), sunset);
    }
#endif
#if STYLE == 2
    gradient = MoodSky(gradient, height, elevation);
#endif
#ifdef NIGHT_SKY
    float moonElevation = -SunPathSun().y;
    float moonVisible = smoothstep(-0.05, 0.12, moonElevation) * (1.0 - day) * (1.0 - rainStrength);
    if (moonVisible > 0.0) {
        vec3 moonDir = -SunPathSun();
        float towardMoon = max(dot(rayDirection, moonDir), 0.0);
#if STYLE == 2
        vec3 halo = MoodRamp(MOOD_MOON_HALO, (float(moonPhase) + 0.5) / 8.0);
        vec3 moonlit = MoodRamp(MOOD_MOONLIT, SunRampPosition(moonElevation));
#else
        vec3 halo = AtmosphereRamp(RAMP_MOON_HALO, (float(moonPhase) + 0.5) / 8.0);
        vec3 moonlit = AtmosphereRamp(RAMP_MOONLIT, SunRampPosition(moonElevation));
#endif
#ifdef BLOOD_MOON
        float blood = BloodMoon();
        halo = mix(halo, vec3(1.00, 0.22, 0.14) * max(dot(halo, vec3(0.2126, 0.7152, 0.0722)) * 1.6, 0.25), blood);
        moonlit = mix(moonlit, vec3(0.42, 0.08, 0.06), blood);
#endif
        gradient += halo * ((pow(towardMoon, 18.0) * 0.55 + pow(towardMoon, 4.0) * 0.06) * moonVisible);
        float side = SunsetSide(rayDirection, moonDir);
        gradient += moonlit * (pow(1.0 - clamp(rayDirection.y, 0.0, 1.0), 3.0)
                               * (0.35 + 0.65 * side) * 0.30 * MoonPhaseLight() * moonVisible);
    }
#ifdef BLOOD_MOON
    gradient *= mix(vec3(1.0), vec3(1.45, 0.70, 0.62), BloodMoon() * 0.7);
#endif
#endif
#ifdef WEATHER_SANDSTORM
    float storm = StormAmount();
    if (storm > 0.0) {
        const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
        vec3 ochre = StormOchre();
        vec3 haze = ochre * (dot(gradient, luma) / dot(ochre, luma));
        gradient = mix(gradient, haze, storm * (0.85 - 0.45 * clamp(height, 0.0, 1.0)));
        gradient += vec3(1.0, 0.55, 0.2) * pow(towardSun, 40.0) * storm * sunVisibility;
    }
#endif
#ifdef WEATHER_BLIZZARD
    float blizzard = BlizzardAmount();
    if (blizzard > 0.0) {
        vec3 pale = vec3(dot(gradient, vec3(0.2126, 0.7152, 0.0722))) * vec3(0.88, 0.92, 1.00) + 0.05 + vec3(0.13, 0.17, 0.21) * clamp(tfxWhiteout, 0.0, 1.0);
        gradient = mix(gradient, pale, blizzard * mix(0.55, 0.85, clamp(tfxWhiteout, 0.0, 1.0)));
    }
#endif

    return gradient;
}

vec3 SkyColor(vec3 rayDirection) {
    return SkyGradient(rayDirection, rayDirection.y);
}

vec3 VisibleSkyColor(vec3 rayDirection) {
    float height = mix(rayDirection.y, min(rayDirection.y, SKY_FOG_HEIGHT), SkyTintHaze());
    vec3 sky = SkyGradient(rayDirection, height);
#ifdef SKY_BIOME_TINT
    sky *= SkyBiomeTint();
#endif
    return SkyWeather(sky);
}

#endif
