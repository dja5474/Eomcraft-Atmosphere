// Lightning and other untextured effects: their color, and the mark that keeps outlines off them.
in vec2 texcoord;
in vec4 glcolor;
layout(location = 0) out vec4 color;
layout(location = 1) out vec4 effectMask;

void main() {
    color = glcolor;
    vec3 encoded = fract(gl_FragCoord.z * vec3(1.0, 255.0, 65025.0));
    encoded -= encoded.yzz * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0);
    effectMask = vec4(encoded, 112.0 / 255.0);
}
