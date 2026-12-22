// A is the world's depth and B the hand's. The hand goes into the front eighth of the depth range, where Trace expects it.
uniform sampler2D tfxDepthA;
uniform sampler2D tfxDepthB;
layout(location = 0) out float depth;

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    float world = texelFetch(tfxDepthA, pixel, 0).r;
    float hand = texelFetch(tfxDepthB, pixel, 0).r;
    depth = hand < 1.0 ? 0.4375 + 0.125 * hand : world;
}
