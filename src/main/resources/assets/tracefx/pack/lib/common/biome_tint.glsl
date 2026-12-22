#ifndef BIOME_TINT_GLSL
#define BIOME_TINT_GLSL

#ifndef VOXY_PATCH
uniform float airClimateWarm;
uniform float airClimateCold;
uniform float airClimateHumid;
uniform float airBiomeSwamp;
uniform float airBiomeCherry;
uniform float airBiomeRiver;
uniform float airBiomeJungle;
uniform float airBiomeBadlands;
uniform float airBiomeFlower;
uniform float blizzardAmount;
uniform vec3 airBiomeTint;

vec3 AirBiomeTint() {
    return airBiomeTint;
}
#else
vec3 AirBiomeTint() {
    vec3 tint = vec3(1.0);
    tint = mix(tint, vec3(1.16, 0.98, 0.78), clamp(airClimateWarm, 0.0, 1.0));
    tint = mix(tint, vec3(0.82, 0.93, 1.10), clamp(airClimateCold, 0.0, 1.0));
    tint = mix(tint, vec3(0.87, 1.05, 0.87), clamp(airClimateHumid, 0.0, 1.0));
    tint = mix(tint, vec3(0.90, 1.04, 0.93), clamp(airBiomeJungle, 0.0, 1.0));
    tint = mix(tint, vec3(0.93, 1.02, 0.66), clamp(airBiomeSwamp, 0.0, 1.0));
    tint = mix(tint, vec3(1.12, 0.90, 1.00), clamp(airBiomeCherry, 0.0, 1.0));

    const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
    tint /= max(dot(tint, luma), 0.25);
    tint = mix(vec3(1.0), tint, clamp(float(AMBIENT_AIR_TINT_STRENGTH), 0.0, 2.0));
    float luminance = dot(tint, luma);
    tint = max(mix(vec3(luminance), tint, 1.35), vec3(0.0));
    return tint * (luminance / max(dot(tint, luma), 1.0e-3));
}
#endif

float BiomeHaze() {
    return clamp(max(airClimateHumid, max(airBiomeJungle, airBiomeSwamp)), 0.0, 1.0);
}

vec3 WaterBiomeTint(vec3 vanillaHue, float light) {
    vec3 hue = vanillaHue / max(max(vanillaHue.r, vanillaHue.g), max(vanillaHue.b, 1.0e-3));
    vec3 tint = hue / vec3(0.276, 0.518, 1.0);
    vec3 climate = vec3(1.0);
    climate = mix(climate, vec3(0.78, 0.92, 1.18), clamp(airClimateCold, 0.0, 1.0));
    climate = mix(climate, vec3(0.82, 1.10, 0.86), clamp(airClimateHumid, 0.0, 1.0));
    climate = mix(climate, vec3(0.74, 1.14, 0.80), clamp(airBiomeJungle, 0.0, 1.0));
    climate = mix(climate, vec3(0.95, 1.08, 0.62), clamp(airBiomeSwamp, 0.0, 1.0));
    climate = mix(climate, vec3(1.18, 0.88, 1.06), clamp(airBiomeCherry, 0.0, 1.0));
    tint *= climate;
    tint /= max(dot(tint, vec3(0.2126, 0.7152, 0.0722)), 0.25);
    return mix(vec3(1.0), tint, float(WATER_BIOME_TINT) * smoothstep(0.10, 0.55, light));
}

#endif
