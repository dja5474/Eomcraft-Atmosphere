#include "/tracefx/fx/depth.glsl"

uniform int fadeBoth;

in vec2 local;
in vec4 tint;
out vec4 color;

void main() {
    HideBehindWorld();
    // Drops are brightest at the front, in a few steps like pixels.
    float shape = fadeBoth != 0 ? 1.0 - abs(local.y * 2.0 - 1.0) : floor(local.y * 6.0 + 1.0) / 6.0;
    color = vec4(tint.rgb * mix(0.85, 1.12, shape), tint.a * shape);
}
