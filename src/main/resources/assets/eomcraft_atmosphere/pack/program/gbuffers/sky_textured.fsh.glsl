uniform sampler2D gtexture;
uniform vec3 sunPosition;
uniform vec3 upPosition;
uniform vec3 skyColor;
uniform vec3 fogColor;
uniform mat4 gbufferModelViewInverse;
uniform int renderStage;

#include "/lib/settings.glsl"
#include "/lib/common/overworld.glsl"
#include "/lib/common/sun_path.glsl"
#include "/lib/water/water.glsl"
uniform float frameTimeCounter;
uniform float rainStrength;
uniform ivec2 eyeBrightnessSmooth;
#include "/lib/atmosphere/sky.glsl"

in vec2 texCoord;
in vec4 vertexColor;
in vec3 viewPosition;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 colorOutput;

#ifdef NIGHT_SKY
uniform sampler2D endNebula;

vec4 EndNebula(vec3 worldDir) {
    const float bandLow = -0.18;
    ivec2 size = textureSize(endNebula, 0);
    float texelAngle = 6.2831853 / float(2 * size.x);
    float elevation = asin(clamp(worldDir.y, -1.0, 1.0));
    int row = size.y - 1 - int(floor((elevation - bandLow) / texelAngle));
    if (row < 0 || row >= size.y) {
        return vec4(0.0);
    }
    float lon = atan(worldDir.z, worldDir.x) / 6.2831853 + 0.5;
    int column = int(floor(lon * float(2 * size.x))) % size.x;
    vec4 nebula = texelFetch(endNebula, ivec2(column, row), 0);
    nebula.a *= smoothstep(bandLow, 0.06, elevation);
    return nebula;
}
#endif

void main() {
    vec4 albedo = texture(gtexture, texCoord) * vertexColor;
    if (albedo.a < 0.05) {
        discard;
    }

    vec3 viewDir = normalize(viewPosition);
    float towardSun = dot(viewDir, SunPathSun() * mat3(gbufferModelViewInverse));
    bool isSun = towardSun > 0.15;
#ifdef MC_RENDER_STAGE_SUN
    isSun = renderStage == MC_RENDER_STAGE_SUN;
#ifdef MC_RENDER_STAGE_MOON
    if (renderStage == MC_RENDER_STAGE_MOON && towardSun > 0.15) {
        isSun = true;
    }
    if (renderStage == MC_RENDER_STAGE_SUN && towardSun < -0.15) {
        isSun = false;
    }
#endif
#endif

    if (IsOverworldSky() && isSun) {
        float sunVisibility = SunVisibility(SunPathSun().y);
        float fade = sunVisibility * sunVisibility;
        float horizon = normalize(mat3(gbufferModelViewInverse) * viewDir).y;
        fade *= smoothstep(-0.03, 0.18, horizon);
        if (fade <= 0.02) {
            discard;
        }
#ifdef HDR
        float core = smoothstep(0.55, 0.95, max(albedo.r, max(albedo.g, albedo.b)));
        albedo.rgb *= 1.0 + float(HDR_SUN) * core;
#endif
        albedo.rgb *= fade;
        albedo.a *= fade;
    }
    if (IsOverworldSky() && !isSun) {
        float moonLuma = dot(albedo.rgb, vec3(0.2126, 0.7152, 0.0722));
#if STYLE == 2
        albedo.rgb = mix(albedo.rgb, moonLuma * vec3(0.92, 0.95, 1.00), 0.6);
#endif
#if defined BLOOD_MOON && defined NIGHT_SKY
        albedo.rgb = mix(albedo.rgb, moonLuma * vec3(1.35, 0.30, 0.22), BloodMoon());
#endif
    }
#ifdef WEATHER_SANDSTORM
    float veiled = 1.0 - 0.85 * StormAmount();
    albedo.rgb *= veiled;
    albedo.a *= veiled;
#endif
#ifdef NIGHT_SKY
    if (IsEnd()) {
        vec4 nebula = EndNebula(normalize(mat3(gbufferModelViewInverse) * viewDir));
        albedo.rgb = mix(albedo.rgb, nebula.rgb, nebula.a * 0.9);
    }
#endif

    colorOutput = albedo;
}
