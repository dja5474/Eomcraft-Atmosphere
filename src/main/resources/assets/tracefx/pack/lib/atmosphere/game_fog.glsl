#ifndef GAME_FOG_GLSL
#define GAME_FOG_GLSL

#include "/lib/common/overworld.glsl"

uniform float fogStart;

float GameFogShare() {
    if (isEyeInWater == 1 || isEyeInWater == 2) {
        return 0.0;
    }
    float usual = IsNether() ? min(far, 192.0) * 0.5 : max(far, 32.0);
    return 1.0 - smoothstep(0.55, 0.85, fogEnd / usual);
}

vec3 ApplyGameFog(vec3 color, ScenePixel sp) {
    float share = GameFogShare();
    if (share <= 0.0) {
        return color;
    }
    float distanceTo = sp.sky ? 1.0e4 : sp.distance;
    float start = min(fogStart, fogEnd - 0.5);
    float amount = clamp((distanceTo - start) / max(fogEnd - start, 0.5), 0.0, 1.0);
    return mix(color, fogColor, amount * share);
}

#endif
