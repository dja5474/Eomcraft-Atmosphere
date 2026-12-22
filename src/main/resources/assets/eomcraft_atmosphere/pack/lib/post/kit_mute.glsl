#ifndef KIT_MUTE_GLSL
#define KIT_MUTE_GLSL

#include "/lib/atmosphere/mood_palette.glsl"

#if defined RC && defined RC_COLORED_LIGHT
uniform sampler2D colortex5;
uniform sampler2D colortex10;
#endif

float MuteKeep(ivec2 pixel, ScenePixel sp) {
    if (sp.sky) {
        return 0.0;
    }
    float mark = texelFetch(colortex2, pixel, 0).a;
    if (abs(mark - 64.0 / 255.0) < 0.5 / 255.0 || abs(mark - 116.0 / 255.0) < 0.5 / 255.0) {
        return 1.0;
    }
#if defined RC && defined RC_COLORED_LIGHT
    if (texelFetch(colortex5, pixel, 0).a <= 0.0) {
        return mark >= 0.10 && mark <= 0.22 ? 0.0 : 1.0;
    }
    vec4 info = texelFetch(colortex10, pixel, 0);
    float sky = dot(texture(rcLightmap, vec2(0.5 / 16.0, info.b)).rgb, vec3(0.2126, 0.7152, 0.0722));
    return smoothstep(0.35, 0.75, info.r / (info.r + sky + 1.0e-3));
#else
    return 0.0;
#endif
}

vec3 ApplyMute(vec3 color, ivec2 pixel, ScenePixel sp) {
    float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    vec3 muted = MoodTone(color, MoodRamp(MOOD_GRADE, lum));
    return mix(color, muted, 0.01 * float(GRADE_MUTE) * (1.0 - MuteKeep(pixel, sp)));
}

#endif
