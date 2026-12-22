#ifndef UNDERWATER_GLSL
#define UNDERWATER_GLSL

#include "/lib/water/water_constants.glsl"

vec3 UnderwaterSampleSceneBilinear(vec2 uv) {
    vec2 resolution = vec2(viewWidth, viewHeight);
    vec2 coord = uv * resolution - vec2(0.5);
    vec2 f = fract(coord);
    ivec2 origin = ivec2(floor(coord));
    vec3 a = texelFetch(colortex0, ClampScreenPixel(origin), 0).rgb;
    vec3 b = texelFetch(colortex0, ClampScreenPixel(origin + ivec2(1, 0)), 0).rgb;
    vec3 c = texelFetch(colortex0, ClampScreenPixel(origin + ivec2(0, 1)), 0).rgb;
    vec3 d = texelFetch(colortex0, ClampScreenPixel(origin + ivec2(1, 1)), 0).rgb;
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 ApplyUnderwater(vec3 sceneColor, ivec2 pixel, ScenePixel sp) {
#ifndef UNDERWATER_EFFECT
    return sceneColor;
#else
    if (isEyeInWater != 1) {
        return sceneColor;
    }

    float fogRadius = sp.sky ? max(far, 0.0) : sp.distance;
    vec3 worldPos = sp.playerPos + cameraPosition;

    float globalDaylight = WaterGlobalDaylight(SunPathSun(), vec3(0.0, 1.0, 0.0));
    float localDaylight = UnderwaterEyeDaylight(globalDaylight, eyeBrightnessSmooth);

    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    float warpFade = exp(-fogRadius * 0.014);
    vec2 warp = vec2(
        sin(worldPos.x * 0.52 + worldPos.z * 0.31 + frameTimeCounter * 1.350885),
        cos(worldPos.z * 0.46 - worldPos.x * 0.24 - frameTimeCounter * 1.050688)
    ) * (2.2 / vec2(viewWidth, viewHeight)) * warpFade;

    vec3 warped = sceneColor
                + (UnderwaterSampleSceneBilinear(uv + warp)
                 - texelFetch(colortex0, ClampScreenPixel(pixel), 0).rgb);

    warped *= UnderwaterExtinction(fogRadius, globalDaylight);

    vec3 eyeFogColor = mix(waterColumnNightColor, waterDeepDayColor,
                           localDaylight);
    float fog = UnderwaterFogAmount(fogRadius, localDaylight);

    vec3 absorbed = warped * (1.0 - fog) + eyeFogColor * fog;
    vec3 nightScatter = waterEyeGlowColor * ((1.0 - localDaylight) * fog
                                             * clamp(float(WATER_SURFACE_CYAN), 0.0, 1.0));
    return absorbed + min(nightScatter, vec3(0.18));
#endif
}

vec3 ApplyInLava(vec3 sceneColor, ivec2 pixel, ScenePixel sp) {
    if (isEyeInWater != 2) {
        return sceneColor;
    }
    if (sp.depth >= 0.0 && sp.depth < 0.56) {
        return sceneColor;
    }
    float radius = sp.sky ? 1.0e3 : sp.distance;
    float fog = InLavaFogAmount(radius);
    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    float churn = sin(uv.x * 6.0 + frameTimeCounter * 0.799361) * sin(uv.y * 4.5 - frameTimeCounter * 0.600393);
    vec2 edge = uv - 0.5;
    vec3 lava = vec3(1.00, 0.30, 0.04) * (0.85 + 0.12 * churn) * (1.0 - 0.45 * dot(edge, edge));
    return mix(sceneColor, lava, fog);
}

#endif
