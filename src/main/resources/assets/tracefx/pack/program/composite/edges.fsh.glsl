#include "/lib/settings.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
uniform float viewWidth;
uniform float viewHeight;
uniform float far;
uniform float fogEnd;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform vec3 sunPosition;
uniform vec3 upPosition;
uniform vec3 cameraPosition;
uniform vec3 fogColor;
uniform vec3 skyColor;
uniform mat4 gbufferModelViewInverse;

#ifdef OUTLINE_PARTICLES
#define OUTLINE_DEPTH_TEXTURE depthtex0
#else
#define OUTLINE_DEPTH_TEXTURE depthtex1
#endif

#ifdef HDR
/* RENDERTARGETS: 0 */
#else
/* RENDERTARGETS: 14 */

/*
const int colortex14Format = RGBA16F;
const bool colortex14Clear = true;
const vec4 colortex14ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
*/
#endif
layout(location = 0) out vec4 edgeOutput;

#include "/lib/water/water.glsl"
#include "/lib/outline/outline.glsl"
#include "/lib/outline/rim_light.glsl"

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    vec3 sceneColor = texelFetch(colortex0, pixel, 0).rgb;
#ifdef HDR
    edgeOutput = vec4(ApplyEdges(sceneColor, pixel), 1.0);
#else
    vec3 added = ApplyEdges(sceneColor, pixel) - sceneColor;
    if (all(equal(added, vec3(0.0)))) {
        discard;
    }
    edgeOutput = vec4(added, 1.0);
#endif
}
