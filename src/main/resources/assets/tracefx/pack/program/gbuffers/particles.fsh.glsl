#include "/lib/settings.glsl"

#if defined VANILLA_PARTICLES && defined RC
/* RENDERTARGETS: 0,2,4,5 */
#else
/* RENDERTARGETS: 0,2 */
#endif

#ifdef VANILLA_PARTICLES
#if defined HDR && defined SHADOWS
#include "/lib/lighting/shadows.glsl"
#endif
#ifdef FORWARD_BLOCK_LIGHT
#if !(defined HDR && defined SHADOWS)
uniform vec3 cameraPosition;
#endif
#include "/lib/lighting/block_light.glsl"
#endif

uniform sampler2D gtexture;
#include "/lib/lighting/lightmap.glsl"
uniform float alphaTestRef;

in vec2 lmcoord;
in vec2 texcoord;
in vec4 glcolor;
#ifdef FORWARD_BLOCK_LIGHT
in vec3 blockLightPlayer;
#endif

layout(location = 0) out vec4 color;
layout(location = 1) out vec4 particleMask;
#ifdef RC
layout(location = 2) out vec4 rcAlbedo;
layout(location = 3) out vec4 rcNormal;
#endif

vec3 PackDepth24(float depth) {
    vec3 encoded = fract(depth * vec3(1.0, 255.0, 65025.0));
    encoded -= encoded.yzz * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0);
    return encoded;
}

void main() {
    color = texture(gtexture, texcoord) * glcolor;
    float fullBright = smoothstep(0.90, 0.95, min(lmcoord.x, lmcoord.y));
    vec4 lightColor = vec4(1.0);
    if (fullBright < 1.0) {
        vec4 light = LightmapAt(lmcoord);
#if defined FORWARD_BLOCK_LIGHT || (defined HDR && defined SHADOWS)
        vec3 skyOnly = LightmapAt(vec2(0.5 / 16.0, lmcoord.y)).rgb;
#endif
#ifdef FORWARD_BLOCK_LIGHT
        SetBlockSurface(blockLightPlayer, vec3(0.0, 1.0, 0.0), cameraPosition, false);
        light.rgb = skyOnly + BlockLightSurface(max(light.rgb - skyOnly, 0.0), lmcoord.y);
#endif
#if defined HDR && defined SHADOWS
        light.rgb = skyOnly * SunHdrFactor(vec3(1.0), lmcoord.y, 1.0, 1.0) + max(light.rgb - skyOnly, 0.0);
#endif
        lightColor = mix(light, vec4(1.0), fullBright);
    }
    color *= lightColor;
    if (color.a < alphaTestRef) {
        discard;
    }

    particleMask = vec4(PackDepth24(gl_FragCoord.z), 0.15);
#ifdef RC
    rcAlbedo = vec4(0.0);
    rcNormal = vec4(0.0);
#endif
}
#else
void main() {
    discard;
}
#endif
