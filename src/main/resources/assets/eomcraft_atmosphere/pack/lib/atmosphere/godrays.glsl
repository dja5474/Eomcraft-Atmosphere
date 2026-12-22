#include "/lib/common/overworld.glsl"
#include "/lib/common/sun_path.glsl"
#include "/lib/atmosphere/sandstorm.glsl"

float SkyVisibilityAt(ivec2 pixel) {
    return ReadSurfaceDepth(pixel) >= SKY_DEPTH ? 1.0 : 0.0;
}

vec3 MarchGodrays(vec3 sceneColor, ivec2 pixel, vec3 lightView,
                      float elevationFade, float strength, vec3 shaft) {
    vec4 lightClip = gbufferProjection * vec4(lightView, 1.0);
    if (lightClip.w <= 0.0) {
        return sceneColor;
    }

    vec2 resolution = vec2(viewWidth, viewHeight);
    vec2 lightPixel = (lightClip.xy / lightClip.w * 0.5 + 0.5) * resolution;

    vec2 toLight = lightPixel - vec2(pixel);
    float span = length(toLight);
    if (span < 1.0) {
        return sceneColor;
    }

    float distNorm = span / max(resolution.y, 1.0);
    if (distNorm >= 0.85) {
        return sceneColor;
    }

    int steps = int(GODRAY_STEPS);
    vec2 stride = toLight / float(steps);
    float dither = Dither2x2(pixel);

    float accum = 0.0;
    float weight = 1.0;
    float total = 0.0;
    for (int i = 0; i < steps; ++i) {
        vec2 samplePos = vec2(pixel) + stride * (float(i) + dither);
        ivec2 rawTap = ivec2(floor(samplePos + 0.5));
        if (rawTap.x >= 0 && rawTap.x < int(viewWidth) && rawTap.y >= 0 && rawTap.y < int(viewHeight)) {
            accum += SkyVisibilityAt(rawTap) * weight;
        }
        total += weight;
        weight *= float(GODRAY_DECAY);
    }
    accum /= max(total, NUMERIC_EPSILON);

    float radial = 1.0 - smoothstep(0.0, 0.85, distNorm);

    float amount = accum * radial * elevationFade * strength;
    if (amount <= 0.0) {
        return sceneColor;
    }

    return sceneColor + min(shaft * amount, vec3(amount)) * (1.0 - clamp(sceneColor, 0.0, 1.0));
}

vec3 ApplyGodrays(vec3 sceneColor, ivec2 pixel, ScenePixel sp) {
#ifndef GODRAYS
    return sceneColor;
#else
    if (!IsOverworldSky()) {
        return sceneColor;
    }

    if (isEyeInWater == 1) {
        return sceneColor;
    }
    if (WaterCoversPixel(pixel, sp.depth)) {
        return sceneColor;
    }
    float skyAccess = smoothstep(0.02, 0.30, float(eyeBrightnessSmooth.y) / 240.0);
    if (skyAccess <= 0.0) {
        return sceneColor;
    }

    float storm = (1.0 - 0.8 * StormAmount()) * skyAccess;

    vec3 sunView = SunPathSun() * mat3(gbufferModelViewInverse);
    float sunElevation = SunPathSun().y;
    float sunFade = SunVisibility(sunElevation);
    sunFade *= sunFade;
    if (sunFade > 0.0) {
        return MarchGodrays(sceneColor, pixel, sunView * 100.0, sunFade,
                                float(GODRAY_STRENGTH) * storm,
                                vec3(1.0, 0.92, 0.78));
    }

#ifdef MOON_GODRAYS
    float moonFade = smoothstep(-0.05, 0.20, -sunElevation);
    if (moonFade > 0.0) {
        return MarchGodrays(sceneColor, pixel, sunView * -100.0, moonFade,
                                float(GODRAY_STRENGTH) * storm
                                * clamp(float(MOON_GODRAY_STRENGTH), 0.0, 1.0),
                                vec3(0.72, 0.82, 1.00));
    }
#endif
    return sceneColor;
#endif
}
