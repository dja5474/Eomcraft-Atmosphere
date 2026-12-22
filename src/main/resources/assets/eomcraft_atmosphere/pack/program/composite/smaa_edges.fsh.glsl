#include "/lib/settings.glsl"

#include "/lib/post/kit_smaa.glsl"

uniform sampler2D colortex0;

in vec2 texcoord;

/* RENDERTARGETS: 2 */
layout(location = 0) out vec4 SmaaEdges;

void main() {
    ivec2 GlobalPos = ivec2(gl_FragCoord.xy);
    ivec2 LastPos = ivec2(resolution) - 1;

    vec3 Center = texelFetch(colortex0, GlobalPos, 0).rgb;
    vec3 Left = texelFetch(colortex0, max(GlobalPos + ivec2(-1, 0), ivec2(0)), 0).rgb;
    vec3 Up = texelFetch(colortex0, max(GlobalPos + ivec2(0, -1), ivec2(0)), 0).rgb;

    vec2 D2 = vec2(redmeanSq(Center, Left), redmeanSq(Center, Up));

    float ThresholdSq = float(SMAA_THRESHOLD) * float(SMAA_THRESHOLD);

    vec2 Edges = step(ThresholdSq, D2);

    if (Edges.x + Edges.y < 0.5) {
        SmaaEdges = vec4(0.0);
        return;
    }

    vec3 Right = texelFetch(colortex0, min(GlobalPos + ivec2(1, 0), LastPos), 0).rgb;
    vec3 Down = texelFetch(colortex0, min(GlobalPos + ivec2(0, 1), LastPos), 0).rgb;

    vec3 Left2 = texelFetch(colortex0, max(GlobalPos + ivec2(-2, 0), ivec2(0)), 0).rgb;
    vec3 Up2 = texelFetch(colortex0, max(GlobalPos + ivec2(0, -2), ivec2(0)), 0).rgb;

    vec2 Dp2 = vec2(redmeanSq(Center, Right), redmeanSq(Center, Down));
    vec2 MaxD2 = max(D2, Dp2);

    vec2 Dp2_2 = vec2(redmeanSq(Center, Left2), redmeanSq(Center, Up2));
    MaxD2 = max(MaxD2, Dp2_2);

    Edges *= step(max(MaxD2.x, MaxD2.y), D2 * 4.0);

    SmaaEdges = vec4(Edges, 0.0, 0.0);
}
