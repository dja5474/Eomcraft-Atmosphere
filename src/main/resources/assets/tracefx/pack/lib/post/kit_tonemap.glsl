#ifndef KIT_TONEMAP_GLSL
#define KIT_TONEMAP_GLSL

// Khronos PBR Neutral tone mapper from the Khronos Group ToneMapping repository under the Apache License 2.0,
// see THIRD-PARTY-LICENSES.txt. Changed: the F90 offset stays zero in darks and eases in over midtones.

#include "/lib/post/kit_settings.glsl"

const float PBR_NEUTRAL_OFFSET = 0.018;
const float PBR_NEUTRAL_START = 0.8 - PBR_NEUTRAL_OFFSET;

vec3 PbrNeutralOffset(vec3 color) {
    float x = min(color.r, min(color.g, color.b));
    return color - PBR_NEUTRAL_OFFSET * smoothstep(0.015, 0.20, x);
}

float PbrNeutralShoulder(float x) {
    const float d = 1.0 - PBR_NEUTRAL_START;
    return x < PBR_NEUTRAL_START ? x : 1.0 - d * d / (x + d - PBR_NEUTRAL_START);
}

vec3 PbrNeutralPlusTonemap(vec3 color) {
    const float desaturation = 0.15;

    color = PbrNeutralOffset(color);
    float peak = max(color.r, max(color.g, color.b));
    if (peak < PBR_NEUTRAL_START) {
        return color;
    }

    float newPeak = PbrNeutralShoulder(peak);
    color = vec3(PbrNeutralShoulder(color.r), PbrNeutralShoulder(color.g), PbrNeutralShoulder(color.b));

    float g = 1.0 - 1.0 / (desaturation * (peak - newPeak) + 1.0);
#ifdef HDR
    return mix(color, vec3(newPeak), g * clamp(color / newPeak, 0.0, 1.0));
#else
    return mix(color, vec3(newPeak), g);
#endif
}

#ifdef HDR
vec3 VanillaHdrShoulder(vec3 color) {
    vec3 linear = pow(max(color, vec3(0.0)), vec3(2.2));
    float peak = max(linear.r, max(linear.g, linear.b));
    float newPeak = PbrNeutralShoulder(peak);
    if (peak <= newPeak) {
        return color;
    }
    linear *= newPeak / peak;
    float g = 1.0 - 1.0 / (0.15 * (peak - newPeak) + 1.0);
    return pow(mix(linear, vec3(newPeak), g), vec3(1.0 / 2.2));
}
#endif

vec3 kitApplyTonemap(vec3 color) {
#if TONEMAP == 3
    vec3 linear = pow(max(color, vec3(0.0)), vec3(2.2)) * float(TONEMAP_EXPOSURE);
    vec3 mapped = PbrNeutralPlusTonemap(linear);
    return clamp(pow(mapped, vec3(1.0 / 2.2)), 0.0, 1.0);
#elif defined HDR
    return VanillaHdrShoulder(color);
#else
    return color;
#endif
}

#endif
