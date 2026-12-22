#ifndef WATER_RESOLVE_GLSL
#define WATER_RESOLVE_GLSL

#include "/lib/water/water_constants.glsl"

vec3 ResolveWater(vec3 sceneColor, vec4 descriptor, ivec2 pixel) {
    if (!HasWaterDescriptor(descriptor)) {
        return sceneColor;
    }

    if (!IsWaterSurface(descriptor)) {
        return sceneColor;
    }

    float surfaceDepth = WaterDescriptorDepth(descriptor);
    float backgroundDepth = texelFetch(depthtex1, ClampScreenPixel(pixel), 0).r;
    vec3 surfaceViewPosition = ReconstructViewPosition(pixel, surfaceDepth);

    vec3 backgroundViewPosition = vec3(0.0);

    float thickness = 0.0;
    float signedThickness = -1.0;
    bool entityHit = false;
    if (backgroundDepth < SKY_DEPTH) {
        backgroundViewPosition = ReconstructViewPosition(pixel, backgroundDepth);
        signedThickness = dot(surfaceViewPosition - backgroundViewPosition, normalize(upPosition));
        float verticalThickness = max(signedThickness, 0.0);
        thickness = verticalThickness;
        vec4 entityMask = texelFetch(colortex2, ClampScreenPixel(pixel), 0);
        float entityMaskDepth = UnpackWaterDepth24(entityMask.rgb);
        entityHit = entityMask.a > 0.40 && entityMask.a < 0.60
                 && abs(entityMaskDepth - backgroundDepth) <= DEPTH24_TOLERANCE;
    } else {
        thickness = max(float(WATER_FOG_MAX_VERTICAL_DEPTH) * 4.0,
                        float(WATER_DARK_FOG_FULL_DEPTH));
    }

    float globalDaylight = WaterGlobalDaylight(SunPathSun(), vec3(0.0, 1.0, 0.0));
    float localExposure = WaterDescriptorExposure(descriptor);
    float localDaylight = globalDaylight * localExposure;

    float fogAmount;
    if (entityHit) {
        float path = length(surfaceViewPosition - backgroundViewPosition);
        fogAmount = min(1.0 - exp(-path * float(WATER_ABSORPTION) * 0.10), 0.36);
        fogAmount *= mix(0.88, 0.38, localDaylight);
    } else {
        float fogThickness = min(thickness, float(WATER_FOG_MAX_VERTICAL_DEPTH));
        float fogBandCoverage = clamp(fogThickness / max(thickness, 1.0e-4),
                                      0.0, 1.0);
        float dayFog = min(1.0 - exp(-fogThickness
                                   * float(WATER_ABSORPTION) * 0.18), 0.18);
        float darkFullDepth = max(float(WATER_DARK_FOG_FULL_DEPTH), 1.0);
        float darkFog = 0.72 * clamp(fogThickness / darkFullDepth, 0.0, 1.0);
        float dayCaveFog = min(max(dayFog,
                                   darkFog * (1.0 - localExposure)), 0.55);
        float nightFog = min(darkFog, 0.60);
        fogAmount = clamp(mix(nightFog, dayCaveFog, globalDaylight)
                          * fogBandCoverage * 0.90, 0.0, 1.0);
    }
    float transmittance = 1.0 - fogAmount;

    vec3 deepWater = WaterDeepColor(localDaylight);
    vec4 biomeWater = texelFetch(colortex14, ClampScreenPixel(pixel), 0);
    vec3 bodyTint = WaterBiomeTint(biomeWater.a > 0.5 ? biomeWater.rgb : vec3(0.276, 0.518, 1.0),
                                   localDaylight);
    deepWater *= bodyTint;

#ifdef WATER_SECOND_FOG
    vec3 extinction = WaterColumnExtinction(thickness, globalDaylight);
    if (entityHit) {
        extinction = vec3(1.0);
    }
    extinction = min(extinction * bodyTint, vec3(1.0));
    vec3 columnScatter = mix(waterColumnNightColor, deepWater,
                             clamp(globalDaylight, 0.0, 1.0));
    vec3 fogged = sceneColor * transmittance
                + deepWater * (1.0 - transmittance);
    vec3 absorbed = fogged * extinction
                  + columnScatter * (1.0 - extinction);
#else
    vec3 absorbed = sceneColor * transmittance
                  + deepWater * (1.0 - transmittance);
#endif
    vec3 nightScatter = waterNightColor * ((1.0 - localDaylight) * fogAmount
                                             * clamp(float(WATER_SURFACE_CYAN), 0.0, 1.0));
    vec3 scatter = min(nightScatter, vec3(0.18));
    vec3 result = absorbed + scatter;
#if WATER_STYLE == 3
    if (biomeWater.a > 0.5) {
        result = mix(sceneColor, result, clamp((biomeWater.a - 0.55) / 0.45, 0.0, 1.0));
    }
#endif

#if WATER_STYLE == 2
    if (dot(surfaceViewPosition, normalize(upPosition)) < 0.0) {
        vec3 surfacePlayer = mat3(gbufferModelViewInverse) * surfaceViewPosition
                           + gbufferModelViewInverse[3].xyz;
        float distanceTo = length(surfaceViewPosition);
        vec4 shore = AnimeWaterShore(ShoreMapDistanceAt(surfacePlayer, 1.2), surfacePlayer + cameraPosition,
                                     frameTimeCounter, localDaylight, distanceTo);
        result = mix(result, shore.rgb * mix(0.45, 1.0, localExposure), shore.a);
#ifdef WATER_WAKES
        vec4 contact = AnimeWaterContact(ShoreContactWakeAt(surfacePlayer), surfacePlayer + cameraPosition,
                                         frameTimeCounter, localDaylight, distanceTo,
                                         distanceTo * 2.0 * gbufferProjectionInverse[1][1] / viewHeight);
        result = mix(result, contact.rgb * mix(0.45, 1.0, localExposure), contact.a);
#endif
    }
#elif WATER_STYLE == 1 && defined WATER_WAKES
    if (dot(surfaceViewPosition, normalize(upPosition)) < 0.0) {
        float distanceTo = length(surfaceViewPosition);
        vec3 surfacePlayer = mat3(gbufferModelViewInverse) * surfaceViewPosition
                           + gbufferModelViewInverse[3].xyz;
        vec3 surfaceWorld = surfacePlayer + cameraPosition;
        ivec2 texel = PixelWaterTexel(surfaceWorld);
        float shore = ShoreMapDistanceAt(PixelWaterTexelCenter(texel, surfaceWorld.y) - cameraPosition, 0.625) * 16.0;
        vec3 viewDir = surfacePlayer / max(distanceTo, 1.0e-4);
        float across = distanceTo * 32.0 * gbufferProjectionInverse[1][1] / viewHeight;
        vec2 texelsPerPixel = vec2(across, across / max(abs(viewDir.y), 0.05));
        float detail = 1.0 - smoothstep(0.9, 1.8, texelsPerPixel.y);
        vec3 sunDirection = SunPathSun();
        float towardSun = max(dot(normalize(viewDir.xz + 1.0e-4), normalize(sunDirection.xz + 1.0e-4)), 0.0);
        float sunset = PixelWaterSunset(sunDirection.y) * localExposure * (0.30 + 0.70 * towardSun);
        vec4 foam = PixelWaterShoreFoam(texel, int(frameTimeCounter * PIXEL_WATER_FPS), shore, detail,
                                        texelsPerPixel, localDaylight, sunset);
        result = mix(result, foam.rgb * mix(0.40, 1.0, localExposure), foam.a);
    }
#endif
    return result;
}

#endif
