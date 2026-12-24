#ifndef CLOUD_MASK_GLSL
#define CLOUD_MASK_GLSL

/*
const int colortex15Format = RGBA16F;
*/
const bool colortex15Clear = false;

#if RC_DEBUG != 6 && !defined TFX_PLAIN
uniform sampler2D colortex15;

int CloudMaskLayers(ivec2 pixel) {
    return ~int(texelFetch(colortex15, pixel >> 2, 0).g + 0.5) & 3;
}

vec2 CloudMaskReach(ivec2 pixel) {
    vec2 reach = texelFetch(colortex15, pixel >> 2, 0).ba;
    return vec2(reach.x * 0.97 - 6.0, reach.y > 64.0 ? reach.y * 1.03 + 6.0 : 1.0e20);
}
#else
int CloudMaskLayers(ivec2 pixel) {
    return 3;
}

vec2 CloudMaskReach(ivec2 pixel) {
    return vec2(-1.0, 1.0e20);
}
#endif

#endif
