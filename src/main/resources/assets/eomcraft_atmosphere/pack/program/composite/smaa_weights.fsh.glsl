#include "/lib/settings.glsl"

#include "/lib/post/kit_smaa.glsl"

in vec2 texcoord;

/* RENDERTARGETS: 2 */
layout(location = 0) out vec4 SmaaEdges;

void main() {
    ivec2 GlobalPos = ivec2(gl_FragCoord.xy);
    vec2 Center = texelFetch(colortex2, GlobalPos, 0).rg;
    if (Center.r + Center.g <= 0.0) {
        SmaaEdges = vec4(0.0);
        return;
    }

    vec2 Pos = gl_FragCoord.xy;
    vec2 Texcoord = texcoord;
    vec4 Color = vec4(0.0);
    float searchDist = float(SMAA_SEARCH_DISTANCE);

    if (Center.g > 0.0) {
        vec4 hOff = fma(resolutionInv.xyxy, vec4(-0.25, -0.125, 1.25, -0.125), Texcoord.xyxy);
        vec2 hEnd = fma(resolutionInv.xx, vec2(-searchDist, searchDist), hOff.xz);
        vec3 Coords;
        vec2 d;
        Coords.x = SMAASearchXLeft(hOff.xy, hEnd.x);
        Coords.y = fma(resolutionInv.y, -0.25, Texcoord.y);
        d.x = Coords.x;

        float eL = textureLod(colortex2, Coords.xy, 0.0).r;

        Coords.z = SMAASearchXRight(hOff.zw, hEnd.y);
        d.y = Coords.z;

        d = sqrt(abs(round(fma(resolution.xx, d, -Pos.xx))));

        float eR = textureLod(colortex2, Coords.zy + vec2(resolutionInv.x, 0.0), 0.0).r;

        Color.rg = sample_area(d.x, d.y, eL, eR);
    }
    if (Center.r > 0.0) {
        vec4 vOff = fma(resolutionInv.xyxy, vec4(-0.125, -0.25, -0.125, 1.25), Texcoord.xyxy);
        vec2 vEnd = fma(resolutionInv.yy, vec2(-searchDist, searchDist), vOff.yw);
        vec3 Coords;
        vec2 d;
        Coords.y = SMAASearchYUp(vOff.xy, vEnd.x);
        Coords.x = fma(resolutionInv.x, -0.25, Texcoord.x);
        d.x = Coords.y;

        float eL = textureLod(colortex2, Coords.xy, 0.0).g;

        Coords.z = SMAASearchYDown(vOff.zw, vEnd.y);
        d.y = Coords.z;

        d = sqrt(abs(round(fma(resolution.yy, d, -Pos.yy))));

        float eR = textureLod(colortex2, Coords.xz + vec2(0.0, resolutionInv.y), 0.0).g;

        Color.ba = sample_area(d.x, d.y, eL, eR);
    }

    SmaaEdges = Color;
}
