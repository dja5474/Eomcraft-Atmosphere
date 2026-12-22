#include "/lib/settings.glsl"

layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
const vec2 workGroupsRender = vec2(1.0, 1.0);

#ifdef OVERLAY_PASS
layout(rg16f) uniform image2D colorimg11;

uniform float viewWidth;
uniform float viewHeight;
#ifdef MOTES_COMPUTE
uniform float rainStrength;
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;
uniform vec3 sunPosition;
uniform vec3 upPosition;
uniform mat4 gbufferModelViewInverse;
#endif

#include "/lib/common/biome_tint.glsl"
#include "/lib/common/overworld.glsl"
#include "/lib/atmosphere/sandstorm.glsl"
#ifdef MOTES_COMPUTE
#include "/lib/atmosphere/motes_gate.glsl"
#endif
#endif

void main() {
#ifdef OVERLAY_PASS
    bool overlayActive = false;
#ifdef STORM_PASS
    if (StormAmount() > 0.0) {
        overlayActive = true;
    }
#endif
#ifdef MOTES_COMPUTE
    if (!overlayActive && MotesActiveMask() != 0) {
        overlayActive = true;
    }
#endif
    if (!overlayActive) {
        return;
    }
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    if (all(lessThan(pixel, ivec2(viewWidth, viewHeight)))) {
        imageStore(colorimg11, pixel, vec4(0.0));
    }
#endif
}
