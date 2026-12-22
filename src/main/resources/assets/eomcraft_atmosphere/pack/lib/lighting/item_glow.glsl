#ifndef ITEM_GLOW_GLSL
#define ITEM_GLOW_GLSL

#include "/lib/lighting/emissive_mask.glsl"

#ifdef HDR
uniform int currentRenderedItemId;

bool IsGlowItem() {
    return currentRenderedItemId >= 20001 && currentRenderedItemId <= 20009 && currentRenderedItemId != 20007;
}

vec3 ItemGlow(vec3 lit, vec3 albedo) {
    float bright = EmissiveTexelMask(albedo);
    return mix(lit, albedo * float(HDR_EMISSIVE), bright);
}
#endif

#endif
