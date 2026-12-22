uniform sampler2D Sampler0;
in vec2 shadowUv;
in float shadowAlpha;
layout(location = 0) out vec4 color;

void main() {
    if (texture(Sampler0, shadowUv).a * shadowAlpha < 0.1) {
        discard;
    }
    color = vec4(1.0);
}
