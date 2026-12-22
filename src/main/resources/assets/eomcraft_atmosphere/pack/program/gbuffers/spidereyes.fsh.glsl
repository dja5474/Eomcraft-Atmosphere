#include "/lib/settings.glsl"
#include "/lib/lighting/emissive_mask.glsl"

uniform sampler2D gtexture;

in vec2 texcoord;
in vec4 glcolor;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 color;

void main() {
    vec4 rawTex = texture(gtexture, texcoord);
    color = rawTex * glcolor;
    if (color.a < 0.004) {
        discard;
    }
#ifdef HDR
    color.rgb *= mix(1.0, float(HDR_EMISSIVE), EmissiveTexelMask(rawTex.rgb));
#endif
}
