#include "/lib/common/overworld.glsl"
#include "/lib/common/sun_path.glsl"
#include "/lib/atmosphere/sky.glsl"
#include "/lib/atmosphere/atmosphere_art.glsl"

vec3 ViewRay(ivec2 pixel) {
    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    vec4 clip = vec4(uv * 2.0 - 1.0, -1.0, 1.0);
    vec4 view = gbufferProjectionInverse * clip;
    return normalize(mat3(gbufferModelViewInverse) * (view.xyz / view.w));
}

struct ScenePixel {
    float depth;
    bool sky;
    float distance;
    vec3 direction;
    vec3 playerPos;
};

ScenePixel ReadScenePixel(ivec2 pixel) {
    ScenePixel sp;
    sp.depth = ReadSurfaceDepth(pixel);
    sp.sky = sp.depth >= SKY_DEPTH;
    sp.direction = ViewRay(pixel);
    if (sp.sky) {
        sp.distance = SKY_DISTANCE;
        sp.playerPos = sp.direction * 1.0e4;
    } else {
        vec3 view = ReconstructViewPosition(pixel, sp.depth);
        sp.distance = length(view);
        sp.playerPos = (gbufferModelViewInverse * vec4(view, 1.0)).xyz;
    }
    return sp;
}

float SunElevation() {
    return SunPathSun().y;
}

float SunVisibility() {
    return SunVisibility(SunElevation());
}

vec3 HorizonColor() {
    float elevation = SunElevation();
    vec3 horizon = HorizonColor(SunPathSun(), vec3(0.0, 1.0, 0.0));
    vec3 day = mix(horizon, fogColor, 0.35);
    vec3 warm = mix(horizon, day, smoothstep(-0.10, 0.25, elevation));
    return warm;
}

vec3 BaseSkyColor(vec3 rayDirection) {
    return VisibleSkyColor(rayDirection);
}

#if CLOUD_STYLE > 0 && defined SCENE_CLOUDS_PRECOMPUTED
#include "/lib/atmosphere/cloud_mask.glsl"
#endif

#if CLOUD_STYLE > 0 && !defined SCENE_CLOUDS_PRECOMPUTED && !defined SCENE_NO_CLOUDS
#include "/lib/atmosphere/cloud_palette.glsl"

#include "/lib/atmosphere/cloud_shapes.glsl"
#include "/lib/atmosphere/cloud_mask.glsl"

vec4 Cloud2DLayer(vec3 rayDirection, float terrainDist, float altitude,
                  float clump, vec2 wind, float coverageBias,
                  float opacityScale, float haze, float rimScale) {
    float opacity = clamp(float(CLOUD_OPACITY), 0.0, 1.0) * opacityScale;
    if (opacity <= 0.0) {
        return vec4(0.0);
    }
    float bend = CloudBend(rayDirection);
    float planeDist = CloudPlaneHit(rayDirection, bend, altitude);
    if (planeDist <= 0.0 || planeDist > terrainDist) {
        return vec4(0.0);
    }

    vec3 hit = cameraPosition + rayDirection * planeDist;
    hit.xz += wind * frameTimeCounter;
    vec2 cells = floor(hit.xz / CLOUD2D_CELL);
    planeDist = CloudPlaneHit(rayDirection, bend, altitude + Cloud2DSwell(cells));
    if (planeDist <= 0.0 || planeDist > terrainDist) {
        return vec4(0.0);
    }
    hit = cameraPosition + rayDirection * planeDist;
    hit.xz += wind * frameTimeCounter;
    cells = floor(hit.xz / CLOUD2D_CELL);
    float distXZ = planeDist * length(rayDirection.xz);
    float coverage = Cloud2DCoverage(cells, clump, coverageBias);

    float fade = 1.0 - smoothstep(CLOUD_RENDER_DISTANCE * 0.55,
                                  CLOUD_RENDER_DISTANCE, distXZ);
    float alpha = opacity * coverage * fade;
    if (alpha <= 0.0) {
        return vec4(0.0);
    }

    vec3 cloudColor = CloudBaseColor(rayDirection, 1.0) + CloudSunRim(rayDirection) * rimScale;
    cloudColor = mix(cloudColor, BaseSkyColor(rayDirection), haze);
    cloudColor = CloudHorizonBlend(cloudColor, rayDirection, distXZ);
    return vec4(cloudColor, alpha);
}

#if CLOUD_STYLE == 2
// Story clouds are based on Spices Up Clouds by Tixul and not_thefirst under the MIT license.
vec4 StoryCloudLayer(vec3 rayDirection, float terrainDist, float altitude, float clump, vec2 wind) {
    int face;
    float t = StoryCloudMarch(rayDirection, altitude, altitude + STORY_CLOUD_HEIGHT, terrainDist,
                              clump, wind, face);
    if (t < 0.0) {
        return vec4(0.0);
    }
    vec3 hit = cameraPosition + rayDirection * t;
    hit.y = CloudRayY(rayDirection, CloudBend(rayDirection), t);
    float share = clamp((hit.y - altitude) / STORY_CLOUD_HEIGHT, 0.0, 1.0);
    float below = clamp((altitude + STORY_CLOUD_HEIGHT * 0.5 - cameraPosition.y) / (STORY_CLOUD_HEIGHT * 0.5),
                        -1.0, 1.0);
    float alpha = clamp(0.8 - mix(1.0 - share, share, below * 0.5 + 0.5), 0.0, 0.8);
    vec3 cloudPos = vec3(hit.x + wind.x * frameTimeCounter, hit.y - altitude, hit.z + wind.y * frameTimeCounter);
    float bands = alpha / 0.8 * 4.0 + 0.001 + 0.99 * CloudDissolve(cloudPos, face);
    alpha = 0.8 * min(floor(bands), 4.0) / 4.0;
    alpha *= 1.0 - smoothstep(CLOUD_RENDER_DISTANCE * 0.55, CLOUD_RENDER_DISTANCE,
                              t * length(rayDirection.xz));
    if (alpha < 0.1) {
        return vec4(0.0);
    }
    vec3 color = CloudBaseColor(rayDirection, share) + CloudSunRim(rayDirection);
    color = CloudHorizonBlend(color, rayDirection, t * length(rayDirection.xz));
    return vec4(color, alpha);
}
#elif CLOUD_STYLE == 3
vec4 AnimeCloudLayer(vec3 rayDirection, float terrainDist, float altitude, vec2 wind, ivec2 tile,
                     bool highLayer, float spread, int steps, vec2 reach) {
    AnimeSetup s = AnimeSetupFor(highLayer);
    AnimeHit found;
    if (!AnimeCloudMarch(rayDirection, terrainDist, altitude, wind, tile, spread, steps, s, reach, found)) {
        return vec4(0.0);
    }
    vec3 sky = BaseSkyColor(rayDirection);

    vec3 sunDir = SunPathSun();
    float elevation = sunDir.y;
    vec3 lightDir = elevation > -0.08 ? sunDir : -sunDir;
    float x = SunRampPosition(elevation);
    const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
    float warmSky = SkyTintHaze();
    vec3 ambient = mix((sky + CloudZenithColor()) * 0.5, VisibleSkyColor(vec3(0.0, 1.0, 0.0)), warmSky);
    vec3 ambientHue = mix(vec3(1.0), ambient / max(dot(ambient, luma), 1.0e-3), 0.6);
    vec3 lit = AtmosphereRamp(RAMP_ANIME_LIGHT, x);
    vec3 shade = AtmosphereRamp(RAMP_ANIME_SHADE, x);
    vec3 deep = AtmosphereRamp(RAMP_ANIME_DEEP, x);
#if STYLE == 2
    lit = MoodTone(lit, MoodRamp(MOOD_CLOUD_TOP, x));
    shade = MoodTone(shade, MoodRamp(MOOD_CLOUD_BOTTOM, x));
    deep = MoodTone(deep, MoodRamp(MOOD_CLOUD_BOTTOM, x)) * 0.85;
#endif
    float ambientShare = mix(0.75, 0.7, warmSky);
    float warmLift = 1.0 + 0.10 * warmSky;
    shade = mix(shade, ambientHue * dot(shade, luma), ambientShare) * warmLift;
    deep = mix(deep, ambientHue * dot(deep, luma), ambientShare) * warmLift;
    vec3 pale = mix(lit, shade, 0.40);

    vec3 facing = normalize(vec3(rayDirection.x, rayDirection.y * rayDirection.y * rayDirection.y, rayDirection.z));
    vec3 side = lightDir - facing * dot(lightDir, facing);
    float fromAbove = mix(0.45, 0.72, clamp(lightDir.y, 0.0, 1.0)) - 0.6 * lightDir.y;
    float light = dot(found.normal, side) * 0.6 + found.normal.y * fromAbove - dot(found.normal, facing) * 0.55
                - (0.12 - 0.12 * clamp(found.height * 1.4, 0.0, 1.0)) * 0.9;
    vec3 color = light > 0.35 ? lit : (light > -0.05 ? pale : (light > -0.75 ? shade : deep));
    color *= 0.95 + 0.10 * found.blob;
    float towardSun = dot(rayDirection, sunDir);
    vec3 sunSide = sunDir - rayDirection * towardSun;
    float distXZ = found.t * length(rayDirection.xz);
    float rim = smoothstep(0.88, 0.91, towardSun) * step(-0.35, dot(found.normal, rayDirection))
              * step(0.30 * length(sunSide) + 1.0e-6, dot(found.normal, sunSide));
    rim *= (highLayer ? 0.25 : 0.60) * SunVisibility(elevation) * (1.0 - smoothstep(800.0, 2000.0, distXZ));
    color = mix(color, lit, rim);
    float litSide = step(0.05, light);
    float sunset = CloudSunsetAmount();
    if (sunset > 0.0) {
        color = mix(color, SunsetCloudColor(rayDirection) * mix(0.75, 1.15, litSide), sunset * 0.45);
    }
    color = mix(color, vec3(0.40, 0.43, 0.48) * mix(0.8, 1.0, litSide), rainStrength * 0.60);

    color = mix(color, sky, smoothstep(300.0, 2400.0, distXZ) * 0.85);
    color = CloudHorizonBlend(color, rayDirection, distXZ);
    float alpha = CloudDistanceFade(rayDirection, found.t) * found.fade;
    return vec4(color, alpha);
}
#endif

#endif

vec3 ApplyFogLayer(vec3 sceneColor, float radius, vec3 rayDirection, vec3 playerPos) {
#ifndef ATMOSPHERE_FOG
    return sceneColor;
#else
    float amount = FogAmount(playerPos);
#ifdef WEATHER_SANDSTORM
    float storm = StormAmount() * SkyWeatherShown();
    if (storm > 0.0) {
#ifdef ATMOSPHERE_VOLUMETRIC
        amount = 1.0 - (1.0 - amount) * exp(-0.006 * storm * radius);
#else
        amount = 1.0 - (1.0 - amount) * exp(-0.02 * storm * radius);
#endif
    }
#endif
#ifdef WEATHER_BLIZZARD
    float blizzard = BlizzardAmount() * SkyWeatherShown();
    if (blizzard > 0.0) {
        amount = 1.0 - (1.0 - amount) * exp(-(0.010 * blizzard + 0.07 * tfxWhiteout) * radius);
    }
#endif
    if (amount <= 0.0) {
        return sceneColor;
    }
    vec3 horizon = normalize(vec3(rayDirection.x, SKY_FOG_HEIGHT + 0.6 * max(rayDirection.y, 0.0), rayDirection.z));
    vec3 hazeColor = VisibleSkyColor(horizon);
    float border = FogBorderAt(radius, FogBound());
    if (border > 0.0) {
        hazeColor = mix(hazeColor, VisibleSkyColor(rayDirection), border);
    }
#if FOG_BANDS > 0
    float level = amount * float(FOG_BANDS);
    float band = floor(level);
    amount = (band + smoothstep(0.42, 0.58, level - band)) / float(FOG_BANDS);
#endif
    return mix(sceneColor, hazeColor, amount);
#endif
}

vec3 ApplyDimensionFog(vec3 sceneColor, ScenePixel sp) {
    if (IsEnd()) {
        float worldY = sp.playerPos.y + cameraPosition.y;
        sceneColor = mix(sceneColor, vec3(0.0), 1.0 - smoothstep(-56.0, -8.0, worldY));
    }
    return mix(sceneColor, fogColor, VanillaFogAmount(sp.distance));
}

vec3 ApplyNetherSky(vec3 sceneColor, ScenePixel sp) {
    if (!IsNether() || !sp.sky) {
        return sceneColor;
    }
    float brightness = AtmosphereRamp(RAMP_NETHER_SKY, clamp(sp.direction.y, 0.0, 1.0)).r;
    return fogColor * (brightness * 1.25);
}

vec3 ApplyColorGrade(vec3 color) {
    float w = float(GRADE_WARMTH);
    vec3 warm = color * vec3(1.06, 1.00, 0.93);

    warm = mix(vec3(dot(warm, vec3(0.2126, 0.7152, 0.0722))), warm, 1.05);
    return mix(color, warm, w);
}

vec3 ApplyFog(vec3 sceneColor, ScenePixel sp) {
    if (isEyeInWater == 1 || sp.sky) {
        return sceneColor;
    }
    if (!IsOverworldSky()) {
        return ApplyDimensionFog(sceneColor, sp);
    }
    return ApplyFogLayer(sceneColor, sp.distance, sp.direction, sp.playerPos);
}

#if CLOUD_STYLE > 0 && !defined SCENE_CLOUDS_PRECOMPUTED && !defined SCENE_NO_CLOUDS
void CloudLayers(vec3 rayDirection, float terrainDist, int layers, vec2 reach, out vec4 clouds, out vec4 high) {
    float altitude = float(CLOUD_HEIGHT);
    clouds = vec4(0.0);
    if ((layers & 1) != 0) {
#if CLOUD_STYLE == 2
        clouds = StoryCloudLayer(rayDirection, terrainDist, altitude, 96.0, CLOUD_WIND);
#else
        clouds = AnimeCloudLayer(rayDirection, terrainDist, altitude, CLOUD_WIND, ivec2(0), false,
                                 altitude * float(CLOUD_SPREAD), ANIME_STEPS, reach);
#endif
    }
    high = vec4(0.0);
#if defined CLOUD_SECOND_LAYER && CLOUD_STYLE == 3
    if (clouds.a < 1.0 && (layers & 2) != 0) {
        high = AnimeCloudLayer(rayDirection, terrainDist, altitude * 1.4, CLOUD_ANIME_HIGH_WIND,
                               ivec2(23, 41), true, altitude * float(CLOUD_SPREAD) * 0.5, ANIME_STEPS, vec2(-1.0, 1.0e20));
        high.a *= 0.85;
    }
#elif defined CLOUD_SECOND_LAYER
    if (clouds.a < 1.0 && (layers & 2) != 0) {
        high = Cloud2DLayer(rayDirection, terrainDist, altitude * 1.4,
                            128.0, CLOUD_HIGH_WIND, 0.07,
                            0.40, 0.25, 0.50);
    }
#endif
}
#endif

vec3 ApplyClouds(vec3 sceneColor, ivec2 pixel, ScenePixel sp) {
    if (!IsOverworldSky()) {
        return sceneColor;
    }
    if (isEyeInWater == 1) {
        return sceneColor;
    }
#if CLOUD_STYLE > 0 && defined SCENE_CLOUDS_PRECOMPUTED
    if (!sp.sky) {
        float minCloudY = float(CLOUD_HEIGHT) - 4.0 - (sp.distance * sp.distance) * (0.5 / 8000.0);
        if (cameraPosition.y < minCloudY && cameraPosition.y + sp.playerPos.y < minCloudY) {
            return sceneColor;
        }
    }
    int layers = CloudMaskLayers(pixel);
    if (layers == 0) {
        return sceneColor;
    }
    ivec2 halfMax = max(ivec2(floor(vec2(viewWidth, viewHeight) * 0.5)) - 1, ivec2(0));
    vec4 cloud = texelFetch(colortex14, min(pixel >> 1, halfMax), 0);
    if (cloud.a <= 0.0) {
        return sceneColor;
    }
    return mix(sceneColor, cloud.rgb * 2.0, cloud.a);
#elif CLOUD_STYLE > 0 && !defined SCENE_NO_CLOUDS
    int layers = CloudMaskLayers(pixel);
    if (layers == 0) {
        return sceneColor;
    }
    vec3 rayDirection = sp.direction;
    vec4 clouds;
    vec4 high;
    CloudLayers(rayDirection, sp.sky ? 1.0e20 : sp.distance, layers, CloudMaskReach(pixel), clouds, high);
    sceneColor = mix(sceneColor, high.rgb, high.a);
    return mix(sceneColor, clouds.rgb, clouds.a);
#else
    return sceneColor;
#endif
}
