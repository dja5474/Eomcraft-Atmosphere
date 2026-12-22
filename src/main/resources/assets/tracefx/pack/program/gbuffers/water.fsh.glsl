#include "/lib/settings.glsl"
#include "/lib/water/water.glsl"
uniform vec3 cameraPosition;
uniform mat4 gbufferModelViewInverse;
uniform vec3 sunPosition;
uniform vec3 upPosition;
uniform sampler2D waterNoiseTexture;
#include "/lib/water/water_texture.glsl"
#include "/lib/common/biome_tint.glsl"
#include "/lib/water/water_anime.glsl"

uniform sampler2D gtexture;
#include "/lib/lighting/lightmap.glsl"
#include "/lib/lighting/emissive_mask.glsl"
#include "/lib/lighting/natural_light.glsl"
uniform float alphaTestRef;
uniform float frameTimeCounter;
uniform int isEyeInWater;
#ifdef FORWARD_BLOCK_LIGHT
#include "/lib/lighting/block_light.glsl"
#endif

#if WATER_STYLE == 3
#include "/lib/water/water_pixel.glsl"
#include "/lib/water/shore_map.glsl"

float PixelWaterShore(vec3 playerPoint) {
    return ShoreMapDistanceAt(playerPoint, 0.625) * 16.0;
}
#endif

in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
in vec3 worldPosition;
in vec3 normal;
flat in float isWater;
flat in float isPortal;
in float waterFlowness;
in float waterFalling;

#ifdef FORWARD_BLOCK_LIGHT
in vec3 blockLightPlayer;
#endif

/* RENDERTARGETS: 0,2,3,14 */
layout(location = 0) out vec4 color;
layout(location = 1) out vec4 translucentMask;
layout(location = 2) out vec4 waterDescriptor;
layout(location = 3) out vec4 waterBiomeColor;

vec3 PackDepth24(float depth) {
    vec3 encoded = fract(depth * vec3(1.0, 255.0, 65025.0));
    encoded -= encoded.yzz * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0);
    return encoded;
}

const float TRANSLUCENT_MASK_ALPHA = 196.0 / 255.0;
const float TRANSLUCENT_OUTLINE_MASK_ALPHA = 160.0 / 255.0;

void main() {
    vec4 atlasColor = texture(gtexture, texcoord);
    vec4 lightColor = LightmapAt(lmcoord);
#ifdef FORWARD_BLOCK_LIGHT
    if (isPortal < 0.5) {
        vec3 skyOnly = LightmapAt(vec2(0.5 / 16.0, lmcoord.y)).rgb;
        SetBlockSurface(blockLightPlayer, normalize(normal), cameraPosition, false);
        lightColor.rgb = skyOnly + BlockLightSurface(max(lightColor.rgb - skyOnly, 0.0), lmcoord.y);
    }
#endif
    color = atlasColor * glcolor * lightColor;

    vec3 worldPositionDdx = dFdx(worldPosition);
    vec3 worldPositionDdy = dFdy(worldPosition);
    if (color.a < alphaTestRef) {
        discard;
    }

    float water = isWater;
#ifdef WATER_ALL_TRANSLUCENT
    water = 1.0;
#endif
    if (water <= 0.5 && isPortal <= 0.5) {
        color.rgb *= SurfaceDirectionalShade(normalize(normal), lmcoord.y, false);
    }

#ifdef OUTLINE_TRANSLUCENT_BLOCKS
    float maskAlpha = water > 0.5 ? TRANSLUCENT_MASK_ALPHA
                                  : TRANSLUCENT_OUTLINE_MASK_ALPHA;
#else
    float maskAlpha = TRANSLUCENT_MASK_ALPHA;
#endif
#ifdef HDR
    if (isPortal > 0.5) {
        maskAlpha = maskAlpha < 0.7 ? 164.0 / 255.0 : 190.0 / 255.0;
        float bright = EmissiveTexelMask(atlasColor.rgb);
        color.rgb *= mix(1.0, float(HDR_EMISSIVE), bright);
    }
#endif
    translucentMask = vec4(PackDepth24(gl_FragCoord.z), maskAlpha);

    waterDescriptor = vec4(0.0);
    waterBiomeColor = vec4(0.0);

    if (water > 0.5) {
        waterBiomeColor = vec4(glcolor.rgb / max(max(glcolor.r, glcolor.g), max(glcolor.b, 1.0e-3)), 1.0);
        float globalDaylight = WaterGlobalDaylight(SunPathSun(), vec3(0.0, 1.0, 0.0));
        float localExposure = WaterLocalExposure(lmcoord.y, lightColor.rgb);
        float localDaylight = globalDaylight * localExposure;

        float topFace = step(0.5, normal.y);
        vec3 vertexLit = glcolor.rgb * lightColor.rgb;

        if (isEyeInWater == 1) {
            float baseLight = clamp(dot(max(vertexLit, vec3(0.0)),
                                        vec3(0.2126, 0.7152, 0.0722))
                                  * 1.8, 0.0, 1.0);
            color.rgb = WaterColorRamp(mix(0.10, 0.22, 1.0 - globalDaylight),
                                       globalDaylight)
                      * mix(0.78, 1.15, baseLight);
            color.a = mix(0.08, 0.22, 1.0 - globalDaylight);
        } else {
            if (topFace > 0.5) {
#if WATER_STYLE == 2
                vec3 viewDir = normalize(worldPosition - cameraPosition);
                vec3 sunDirection = SunPathSun();
                float facing = max(-viewDir.y, 0.0);
                float footprint = max(length(worldPositionDdx.xz), length(worldPositionDdy.xz));
                float slope = length(vec2(worldPositionDdx.y, worldPositionDdy.y)) / max(footprint, 1.0e-4);
                float flowness = max(waterFlowness, smoothstep(0.06, 0.10, slope));
                float sunGlint = smoothstep(0.80, 0.97, dot(reflect(viewDir, vec3(0.0, 1.0, 0.0)), sunDirection))
                               * localDaylight;
#ifdef WATER_SURFACE
                vec4 anime = AnimeWaterTop(worldPosition, frameTimeCounter, footprint, flowness,
                                           atlasColor.rgb, textureLod(gtexture, texcoord, 4.0).rgb,
                                           pow(1.0 - facing, 2.4), localDaylight, sunGlint,
                                           max(localDaylight, lmcoord.x));
#else
                vec4 anime = vec4(AnimeWaterRamp(0.16, localDaylight), mix(0.32, 0.55, pow(1.0 - facing, 2.4)));
#endif
                color.rgb = anime.rgb * mix(0.40, 1.0, max(localExposure, lmcoord.x))
                          * AnimeWaterBiomeTint(glcolor.rgb, max(localDaylight, lmcoord.x));
                color.a = anime.a;
#elif WATER_STYLE == 3
                vec3 viewDir = normalize(worldPosition - cameraPosition);
                float footprint = max(length(worldPositionDdx.xz), length(worldPositionDdy.xz));
                float slope = length(vec2(worldPositionDdx.y, worldPositionDdy.y)) / max(footprint, 1.0e-4);
                float flowness = max(waterFlowness, smoothstep(0.06, 0.10, slope));
                vec3 mirrored = reflect(viewDir, vec3(0.0, 1.0, 0.0));
                vec3 sunDirection = SunPathSun();
                vec3 moonDirection = -SunPathSun();
                float glint = max(smoothstep(0.90, 0.985, dot(mirrored, sunDirection)) * localDaylight,
                                  smoothstep(0.93, 0.99, dot(mirrored, moonDirection))
                                  * (1.0 - globalDaylight) * localExposure * 0.6);
                float light = max(localDaylight, lmcoord.x);
                float towardSun = max(dot(normalize(viewDir.xz + 1.0e-4), normalize(sunDirection.xz + 1.0e-4)), 0.0);
                float sunset = PixelWaterSunset(SunPathSun().y) * localExposure
                             * (0.30 + 0.70 * towardSun);
                ivec2 texel = PixelWaterTexel(worldPosition);
                vec3 texelPoint = PixelWaterTexelCenter(texel, worldPosition.y) - cameraPosition;
#ifdef WATER_SURFACE
                vec2 texelsPerPixel = max(abs(worldPositionDdx.xz), abs(worldPositionDdy.xz)) * 16.0;
#else
                vec2 texelsPerPixel = vec2(1.0e3);
                glint = 0.0;
#endif
                int flowTone = PixelWaterFlowTone(atlasColor.rgb, textureLod(gtexture, texcoord, 4.0).rgb);
                float depthShare;
                vec4 pixelWater = PixelWaterTop(texel, frameTimeCounter, PixelWaterShore(texelPoint), flowness,
                                                flowTone, localDaylight, sunset, glint, rainStrength, texelsPerPixel,
                                                pow(1.0 - max(-viewDir.y, 0.0), 2.4), 1.0 - max(flowness, waterFalling),
                                                WaterBiomeTint(glcolor.rgb, light), depthShare);
                color.rgb = pixelWater.rgb * mix(0.40, 1.0, light);
                color.a = pixelWater.a;
                waterBiomeColor.a = 0.55 + 0.45 * depthShare;
#elif WATER_STYLE == 1
                color.rgb = atlasColor.rgb * vertexLit;
                color.a = clamp(atlasColor.a, 0.15, 0.85);
#else
                color.rgb = ApplyWaterTexture(
                    vertexLit, worldPosition, frameTimeCounter, 0.0, topFace,
                    worldPositionDdx.xz, worldPositionDdy.xz,
                    localDaylight, globalDaylight, lmcoord.y);

                float facing = max(normalize(cameraPosition - worldPosition).y, 0.0);
                float fresnelA = pow(1.0 - facing, 2.4);
                color.a = mix(0.10, 0.28, fresnelA);
#endif
            } else {
#if WATER_STYLE == 2
                vec4 anime = AnimeWaterSide(atlasColor.rgb, textureLod(gtexture, texcoord, 4.0).rgb,
                                            localDaylight, max(localDaylight, lmcoord.x));
                color.rgb = anime.rgb * mix(0.40, 1.0, max(localExposure, lmcoord.x))
                          * AnimeWaterBiomeTint(glcolor.rgb, max(localDaylight, lmcoord.x));
                color.a = anime.a;
#elif WATER_STYLE == 3
                float light = max(localDaylight, lmcoord.x);
                int flowTone = PixelWaterFlowTone(atlasColor.rgb, textureLod(gtexture, texcoord, 4.0).rgb);
                float sunset = PixelWaterSunset(SunPathSun().y) * localExposure;
                vec4 pixelWater = PixelWaterSide(flowTone, localDaylight, sunset, WaterBiomeTint(glcolor.rgb, light));
                color.rgb = pixelWater.rgb * mix(0.40, 1.0, light);
                color.a = pixelWater.a;
#else
                color.rgb = vertexLit * mix(vec3(1.0), WaterColorRamp(0.0, globalDaylight), 0.5);
                color.a = clamp(atlasColor.a * 0.55, 0.22, 0.55);
#endif
            }
        }
        waterDescriptor = EncodeWaterDescriptor(localExposure, topFace,
                                                     water, gl_FragCoord.z);
    }
}
