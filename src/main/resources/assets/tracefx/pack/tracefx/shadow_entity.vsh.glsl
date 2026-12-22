#include "/lib/settings.glsl"
#include "/lib/lighting/shadows.glsl"
in vec3 Position;
in vec4 Color;
in vec2 UV0;
out vec2 shadowUv;
out float shadowAlpha;

void main() {
    shadowUv = UV0;
    shadowAlpha = Color.a;
    gl_Position = vec4(ShadowDistortion(ShadowClip(Position)), 1.0);
}
