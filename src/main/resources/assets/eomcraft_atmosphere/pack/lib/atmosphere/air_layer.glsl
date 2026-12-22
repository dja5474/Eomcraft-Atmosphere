#ifndef AIR_LAYER_GLSL
#define AIR_LAYER_GLSL

const float AIR_BASE_DENSITY = 0.0025;

float AirLayerDepth(float y0, float y1, float span, float floorY, float scale) {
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

float AirPhase(float cosTheta, float g) {
    float g2 = g * g;
    return (1.0 - g2) / pow(max(1.0 + g2 - 2.0 * g * cosTheta, 1.0e-4), 1.5);
}

#endif
