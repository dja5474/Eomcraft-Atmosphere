#include "/lib/settings.glsl"
#include "/lib/common/overworld.glsl"
#include "/lib/common/sun_path.glsl"

uniform vec3 skyColor;
uniform vec3 fogColor;
uniform vec3 upPosition;
uniform vec3 sunPosition;
uniform mat4 gbufferModelViewInverse;
uniform int renderStage;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform ivec2 eyeBrightnessSmooth;
#ifdef NIGHT_SKY
uniform mat4 gbufferProjection;
uniform float viewHeight;
#endif

#include "/lib/water/water.glsl"
#include "/lib/atmosphere/sky.glsl"
#ifdef NIGHT_SKY
#include "/lib/atmosphere/night_sky.glsl"
#endif

in vec3 viewPosition;
in vec4 vertexColor;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 colorOutput;

void main() {
#if defined TRACE_END && defined MC_RENDER_STAGE_STARS
    if (renderStage == MC_RENDER_STAGE_STARS) {
        discard;
    }
#endif
    if (!IsOverworldSky()) {
        colorOutput = vec4(vertexColor.rgb, 1.0);
        return;
    }

#ifdef MC_RENDER_STAGE_STARS
    if (renderStage == MC_RENDER_STAGE_STARS) {
#ifdef NIGHT_SKY
        discard;
#else
        colorOutput = vec4(vertexColor.rgb, 1.0);
        return;
#endif
    }
#endif

    vec3 worldDir = normalize(mat3(gbufferModelViewInverse) * viewPosition);
    vec3 color = VisibleSkyColor(worldDir);
#ifdef NIGHT_SKY
    float night = (1.0 - smoothstep(-0.18, 0.02, SunPathSun().y)) * (1.0 - rainStrength);
    if (night > 0.0) {
        float pixelAngle = 2.0 / (abs(gbufferProjection[1][1]) * viewHeight);
#if STYLE == 2
        color += NightSkyArt(worldDir, night, pixelAngle) * 0.5;
#else
        color += NightSkyArt(worldDir, night, pixelAngle);
#endif
#if METEOR_INTERVAL > 0
        color += Meteor(worldDir, night, pixelAngle);
#endif
    }
#endif
    colorOutput = vec4(color, 1.0);
}
