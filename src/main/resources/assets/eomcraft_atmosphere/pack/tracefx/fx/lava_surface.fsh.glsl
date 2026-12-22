#include "/tracefx/fx/depth.glsl"
#include "/tracefx/fx/noise.glsl"

uniform float time;
/** Where the fog of the game begins and ends. */
uniform vec2 fog;

in vec2 place;
in vec3 fromCamera;
out vec4 color;

float Crust(vec2 p) {
    vec2 bend = vec2(Noise(p * 0.35 + time * 0.03), Noise(p * 0.35 + 40.0 - time * 0.025)) - 0.5;
    p += bend * 2.2;
    return 0.60 * Noise(p * 0.36 + vec2(time * 0.024, 9.0)) + 0.29 * Noise(p * 0.80 + vec2(3.0, -time * 0.035)) + 0.11 * Noise(p * 1.9);
}

void main() {
    HideBehindWorld();
    // Sixteen pixels per block.
    vec2 p = (floor(place * 16.0) + 0.5) / 16.0;
    float crust = Crust(p);
    float away = length(fromCamera);
    float fade = (1.0 - smoothstep(64.0, 92.0, away)) * (1.0 - smoothstep(fog.x, fog.y, away));
    // Cooler plates, darker in the middle, with a pale rim, and hot spots between them.
    vec4 tone = vec4(0.0);
    if (crust > 0.555) {
        float deep = floor(smoothstep(0.555, 0.70, crust) * 3.0 + 0.5) / 3.0;
        tone = vec4(mix(vec3(0.66, 0.15, 0.02), vec3(0.50, 0.07, 0.01), deep), 0.56 + 0.10 * deep);
    } else if (crust > 0.541) {
        tone = vec4(0.94, 0.48, 0.22, 0.50);
    } else if (crust < 0.30) {
        tone = vec4(1.00, 0.62, 0.14, 0.22 * smoothstep(0.30, 0.22, crust));
    }
    color = vec4(tone.rgb, tone.a * fade);
}
