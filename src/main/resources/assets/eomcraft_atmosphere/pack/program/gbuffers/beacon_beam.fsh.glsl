uniform sampler2D gtexture;

in vec2 texcoord;
in vec4 glcolor;

/* RENDERTARGETS: 0,2 */
layout(location = 0) out vec4 color;
layout(location = 1) out vec4 effectMask;

vec3 PackDepth24(float depth) {
    vec3 encoded = fract(depth * vec3(1.0, 255.0, 65025.0));
    encoded -= encoded.yzz * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0);
    return encoded;
}

void main() {
    color = texture(gtexture, texcoord) * glcolor;
    effectMask = vec4(PackDepth24(gl_FragCoord.z), 0.85);
}
