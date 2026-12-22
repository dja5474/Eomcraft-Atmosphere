// With the shaders on, the depth of the world is in a texture. Otherwise the depth test does all of the work.
uniform sampler2D worldDepth;
uniform int useWorldDepth;

void HideBehindWorld() {
    if (useWorldDepth != 0 && gl_FragCoord.z > texelFetch(worldDepth, ivec2(gl_FragCoord.xy), 0).r) {
        discard;
    }
}
