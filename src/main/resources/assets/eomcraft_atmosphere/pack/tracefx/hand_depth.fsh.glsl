// Lays the hand over the depths of the world, in the front eighth of the depth range, where Trace expects it.
uniform sampler2D tfxDepthA;
layout(location = 0) out float depth;
layout(location = 1) out float solidDepth;

void main() {
    float hand = texelFetch(tfxDepthA, ivec2(gl_FragCoord.xy), 0).r;
    if (hand >= 1.0) {
        discard;
    }
    depth = 0.4375 + 0.125 * hand;
    solidDepth = depth;
}
