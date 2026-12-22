#include "/lib/settings.glsl"

#include "/lib/post/kit_smaa.glsl"
#if ANTIALIASING == 3
#define TEMPORAL_STEP 1
#include "/lib/post/kit_temporal.glsl"
#endif

uniform sampler2D colortex0;

in vec2 texcoord;

#ifdef TEMPORAL_STEP
/* RENDERTARGETS: 0,12 */
layout(location = 1) out vec4 History;

/*
const int colortex12Format = RGBA8;
const bool colortex12Clear = false;
*/
#else
/* RENDERTARGETS: 0 */
#endif
layout(location = 0) out vec4 Color;

void main() {
    ivec2 Coords = ivec2(gl_FragCoord.xy);
    ivec2 LastPos = ivec2(resolution) - 1;
    vec4 centerW = texelFetch(colortex2, Coords, 0);
    float L = centerW.b;
    float U = centerW.r;
    float R = texelFetch(colortex2, min(Coords + ivec2(1, 0), LastPos), 0).a;
    float D = texelFetch(colortex2, min(Coords + ivec2(0, 1), LastPos), 0).g;

    float Sum = L + U + R + D;
    if (Sum > 0.01) {
        bool h = max(L, R) > max(D, U);
        vec4 Offsets = h ? vec4(-L, 0.0, R, 0.0) : vec4(0.0, -U, 0.0, D);
        vec2 BlendFactor = h ? vec2(L, R) : vec2(U, D);
        BlendFactor /= dot(BlendFactor, vec2(1.0));

        Color.rgb = textureLod(colortex0, texcoord + Offsets.xy * resolutionInv, 0.0).rgb * BlendFactor.x
                  + textureLod(colortex0, texcoord + Offsets.zw * resolutionInv, 0.0).rgb * BlendFactor.y;
        Color.a = 1.0;
    } else {
        Color = texelFetch(colortex0, Coords, 0);
    }
#ifdef TEMPORAL_STEP
    Color.rgb = TemporalResolve(colortex0, Coords, texcoord, Color.rgb, Sum);
    History = vec4(Color.rgb, 1.0);
#endif
}
