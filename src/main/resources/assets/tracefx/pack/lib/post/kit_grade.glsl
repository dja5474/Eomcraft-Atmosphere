#ifndef KIT_GRADE_GLSL
#define KIT_GRADE_GLSL

#include "/lib/post/kit_settings.glsl"

#ifdef CINEMATIC_LIGHT
vec3 kitApplyCinematicCurve(vec3 color) {
    color = clamp(color, 0.0, 1.0);
    float x = dot(color, vec3(0.2126, 0.7152, 0.0722));
    if (x <= 1.0e-4) {
        return color;
    }
    float a = clamp(1.1 * float(CINEMATIC_STRENGTH), 0.0, 1.6);
    float curved = x + a * x * (1.0 - x) * (x - 0.42);
    return clamp(color * (curved / x), 0.0, 1.0);
}
#endif

float kitHighlightArea(float lum) {
    float t = clamp((lum - 0.30) / 0.60, 0.0, 1.0);
    return 0.60 * t * t * t * (1.0 - 0.5 * t) + max(lum - 0.90, 0.0);
}

vec3 kitApplySceneGrade(vec3 color) {
    if (SCENE_BRIGHTNESS == 0 && SCENE_DARKNESS == 0) {
        return color;
    }

    if (SCENE_BRIGHTNESS != 0) {
        float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
        if (SCENE_BRIGHTNESS > 0) {
            vec3 lifted = color + (vec3(1.0) - color) * (SCENE_BRIGHTNESS * 0.9);
            color = mix(color, lifted, smoothstep(0.30, 0.90, lum));
        } else {
            float muted = lum + SCENE_BRIGHTNESS * 0.9 * kitHighlightArea(lum);
            color *= muted / max(lum, 1.0e-4);
        }
    }

    if (SCENE_DARKNESS != 0) {
        float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
        float loMask = 1.0 - smoothstep(0.02, 0.45, lum);
        if (SCENE_DARKNESS > 0) {
            vec3 deepened = color * (1.0 - SCENE_DARKNESS * 0.70);
            color = mix(color, deepened, loMask);
        } else {
            vec3 lifted = color + (vec3(1.0) - color) * (SCENE_DARKNESS * -0.25);
            color = mix(color, lifted, loMask);
        }
    }

    return clamp(color, 0.0, 1.0);
}

vec3 kitApplyFinalGrade(vec3 color) {
    if (TONEMAP_VIBRANCE != 1.0) {
        float gray = (color.r + color.g + color.b) * (1.0 / 3.0);
        float mn = min(color.r, min(color.g, color.b));
        float mx = max(color.r, max(color.g, color.b));
        float weight = clamp((1.0 - (mx - mn)) * (1.0 - mx) * gray * 5.0, 0.0, 1.0);
        vec3 lightness = vec3(0.5 * (mn + mx));
        vec3 boosted = mix(lightness, color, float(TONEMAP_VIBRANCE));
        color = clamp(mix(color, boosted, weight), 0.0, 1.0);
    }
    if (TONEMAP_SATURATION != 1.0) {
        float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
        color = clamp(mix(vec3(lum), color, float(TONEMAP_SATURATION)), 0.0, 1.0);
    }
    if (TONEMAP_GAMMA != 1.0) {
        color = pow(color, vec3(1.0 / float(TONEMAP_GAMMA)));
    }
    return color;
}

#endif
