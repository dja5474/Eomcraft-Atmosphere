#ifndef STYLE_LIGHT_GLSL
#define STYLE_LIGHT_GLSL

#ifndef VOXY_PATCH
#include "/lib/common/overworld.glsl"
#endif

const vec3 STYLE_LUMA = vec3(0.2126, 0.7152, 0.0722);

vec3 StyleRgbToHsv(vec3 c) {
    vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
    vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1.0e-10)), d / (q.x + 1.0e-10), q.x);
}

vec3 StyleHsvToRgb(vec3 c) {
    vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

vec3 StyleTint(float hueDegrees, float saturation) {
    vec3 c = StyleHsvToRgb(vec3(fract(hueDegrees / 360.0), saturation, 1.0));
    return c / max(dot(c, STYLE_LUMA), 1.0e-3);
}

#ifdef STYLE_LIGHT
float StylePaletteHue(float hue, float strength) {
    const float palette[2] = float[2](40.0 / 360.0, 100.0 / 360.0);
    float pull = 0.0;
    for (int i = 0; i < 2; i++) {
        float d = palette[i] - hue;
        d -= floor(d + 0.5);
        pull += d * (1.0 - smoothstep(15.0 / 360.0, 40.0 / 360.0, abs(d)));
    }
    return fract(hue + strength * pull);
}
#endif

#ifdef SHADOW_BIOME_TINT
bool ShadeTintShows() {
#ifdef VOXY_PATCH
    return true;
#else
    return IsOverworldSky();
#endif
}

vec3 ShadowBiomeTint() {
    vec3 tint = StyleTint(235.0, 0.40);
    tint = mix(tint, StyleTint(20.0, 0.70), clamp(airClimateWarm, 0.0, 1.0));
    tint = mix(tint, StyleTint(210.0, 0.55), clamp(airClimateCold, 0.0, 1.0));
    tint = mix(tint, StyleTint(165.0, 0.40), clamp(airClimateHumid, 0.0, 1.0));
    tint = mix(tint, StyleTint(135.0, 0.45), clamp(airBiomeJungle, 0.0, 1.0));
    tint = mix(tint, StyleTint(75.0, 0.55), clamp(airBiomeSwamp, 0.0, 1.0));
    tint = mix(tint, StyleTint(325.0, 0.45), clamp(airBiomeCherry, 0.0, 1.0));
    return tint / max(dot(tint, STYLE_LUMA), 1.0e-3);
}
#endif

vec3 StyleLightRatio(vec3 light, vec3 blockPart, float cleanValue) {
    float value = dot(light, STYLE_LUMA);
    if (value <= 1.0e-5 || cleanValue <= 1.0e-5) {
        return vec3(1.0);
    }
    vec3 painted = light;
    float perceived = pow(cleanValue, 1.0 / 2.2);

#ifdef STYLE_LIGHT
    float blockValue = dot(blockPart, STYLE_LUMA);
    if (blockValue > 1.0e-5) {
        vec3 hsv = StyleRgbToHsv(blockPart);
        float colored = smoothstep(0.12, 0.45, hsv.y);
        if (colored > 0.0) {
            hsv.x = StylePaletteHue(hsv.x, float(STYLE_PALETTE) * colored);
            hsv.y = min(hsv.y * (1.0 + float(STYLE_NEON) * colored), max(hsv.y, 0.9));
            vec3 remapped = StyleHsvToRgb(vec3(hsv.xy, 1.0));
            painted = light - blockPart
                    + remapped * (blockValue / max(dot(remapped, STYLE_LUMA), 1.0e-4));
        }
    }
    float key = smoothstep(0.55, 0.95, perceived);
    painted *= mix(vec3(1.0), StyleTint(float(STYLE_KEY_HUE), 0.45), key * float(STYLE_KEY_STRENGTH));
#endif

#ifdef SHADOW_BIOME_TINT
    if (ShadeTintShows()) {
        float shade = 1.0 - smoothstep(0.30, 0.70, perceived);
        painted *= mix(vec3(1.0), ShadowBiomeTint(), shade * 0.35);
    }
#endif

    vec3 floorLight = max(light, vec3(0.03 * value + 1.0e-4));
    return clamp(painted / floorLight, 0.0, 4.0);
}

#endif
