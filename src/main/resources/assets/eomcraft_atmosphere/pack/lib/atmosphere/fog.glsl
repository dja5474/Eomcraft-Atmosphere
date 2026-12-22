#ifndef FOG_GLSL
#define FOG_GLSL

#include "/lib/common/overworld.glsl"
#include "/lib/common/biome_tint.glsl"
#include "/lib/lod/lod_depth.glsl"

const float FOG_CLEAR_SHARE = 0.25;
const float FOG_CLEAN_DENSITY = 0.80;

float VanillaFogAmount(float distanceTo) {
    float start = IsNether() ? far * 0.05 : far - clamp(far * 0.1, 4.0, 64.0);
    float end = IsNether() ? min(far, 192.0) * 0.5 : far;
    return clamp((distanceTo - start) / max(end - start, 1.0e-3), 0.0, 1.0);
}

float FogPathDepth(float y0, float y1, float span) {
    const float floorY = 63.0;
    const float scale = 48.0;
    float lo = min(y0, y1);
    float hi = max(y0, y1);
    float rise = hi - lo;
    if (rise < 1.0e-3) {
        return span * exp(-max(0.5 * (y0 + y1) - floorY, 0.0) / scale);
    }
    float below = clamp((floorY - lo) / rise, 0.0, 1.0);
    float start = max(lo, floorY);
    float above = hi > floorY
                ? scale * (exp(-(start - floorY) / scale) - exp(-(hi - floorY) / scale))
                : 0.0;
    return span * (below + above / rise);
}

float FogBound() {
    float bound = max(far, 1.0e-6);
    if (fogEnd > 32.0) {
        bound = min(bound, fogEnd);
    }
#ifdef LOD_TERRAIN
    bound = max(bound, LodRenderDistance());
#endif
    return bound;
}

float FogBorderAt(float distanceTo, float bound) {
    float x = clamp((distanceTo - bound * 0.50) / (bound * 0.40), 0.0, 1.0);
    return x * x * x * (x * (x * 6.0 - 15.0) + 10.0);
}

float FogAmountAt(vec3 playerPos) {
#ifndef ATMOSPHERE_FOG
    return 0.0;
#else
    float distanceTo = length(playerPos);
    if (distanceTo <= 0.0) {
        return 0.0;
    }
    float bound = FogBound();
    float density = clamp(float(FOG_DENSITY), 0.0, 1.0);
    float humid = max(BiomeHaze(), rainStrength);

    float clear = min(bound * FOG_CLEAR_SHARE * (1.0 - humid), distanceTo);
    float startY = cameraPosition.y + playerPos.y * (clear / distanceTo);
    float path = FogPathDepth(startY, cameraPosition.y + playerPos.y, distanceTo - clear);
    float depth = path * mix(0.5, 3.0, density) * mix(FOG_CLEAN_DENSITY, 1.0, humid) / bound;
    float haze = 1.0 - exp(-pow(depth, 1.5));

    float edge = FogBorderAt(distanceTo, bound);
    return 1.0 - (1.0 - haze) * (1.0 - edge);
#endif
}

float InLavaFogAmount(float lPos) {
    float reach = fogEnd > 0.0 && fogEnd < 24.0 ? max(fogEnd, 0.5) : 1.0;
    return 1.0 - exp(-2.5 * max(lPos, 0.0) / reach);
}

#endif
