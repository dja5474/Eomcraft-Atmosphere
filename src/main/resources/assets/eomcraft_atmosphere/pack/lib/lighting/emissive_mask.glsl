#ifndef EMISSIVE_MASK_GLSL
#define EMISSIVE_MASK_GLSL

float EmissiveTexelMask(vec3 texel) {
    float peak = max(texel.r, max(texel.g, texel.b));
    float trough = min(texel.r, min(texel.g, texel.b));
    float sat = (peak - trough) / max(peak, 1.0e-4);
    float vivid = smoothstep(0.55, 0.85, sat) * smoothstep(0.52, 0.90, peak);
    float hotCore = smoothstep(0.63, 0.93, peak);
    return max(vivid, hotCore);
}

#endif
