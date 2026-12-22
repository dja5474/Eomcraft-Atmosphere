uniform sampler2D tfxDepthA;
layout(location = 0) out float depth;

void main() {
    depth = texelFetch(tfxDepthA, ivec2(gl_FragCoord.xy), 0).r;
    gl_FragDepth = depth;
}
