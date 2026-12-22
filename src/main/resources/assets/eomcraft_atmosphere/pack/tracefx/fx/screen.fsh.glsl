#include "/tracefx/fx/end_sky.glsl"

// Passes over the whole screen. mode 0: the End sky, 1: a layer that was drawn before, 2: a veil over the sky.
uniform int mode;
uniform mat4 inverseViewProj;
uniform sampler2D layer;
uniform vec4 veil;

in vec2 texcoord;
out vec4 color;

void main() {
    if (mode == 1) {
        color = texelFetch(layer, ivec2(gl_FragCoord.xy), 0);
        return;
    }
    vec4 far = inverseViewProj * vec4(texcoord * 2.0 - 1.0, 1.0, 1.0);
    vec4 near = inverseViewProj * vec4(texcoord * 2.0 - 1.0, -1.0, 1.0);
    vec3 dir = normalize(far.xyz / far.w - near.xyz / near.w);
    if (mode == 2) {
        color = vec4(veil.rgb * mix(1.05, 0.8, clamp(dir.y, 0.0, 1.0)), veil.a * mix(1.0, 0.72, clamp(dir.y, 0.0, 1.0)));
        return;
    }
    color = vec4(EndSky(dir), 1.0);
}
