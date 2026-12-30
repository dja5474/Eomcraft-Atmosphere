// Chunks Fade In replaces the line with _linearFog by its own, which blends the color with the sky. Blending white and
// black tells how much of the chunk shows, and the blending itself happens here, with the sky as Trace draws it.
uniform sampler2D tfxSky;
vec4 _linearFog(vec4 value, float distance, vec4 fog, float start, float end) {
    return value;
}
// #version 330 core
uniform float tfxFadeAnchor;

float TfxFadeSample(vec4 diffuseColor) {
    float v_FragDistance = -1.0;
    vec4 fragColor = diffuseColor;
    fragColor = _linearFog(diffuseColor, v_FragDistance, u_FogColor, u_FogStart, u_FogEnd);
    return fragColor.r;
}

float TfxChunkShare() {
    return clamp(TfxFadeSample(vec4(1.0)) - TfxFadeSample(vec4(vec3(0.0), 1.0)), 0.0, 1.0);
}

// The same pattern as a 4x4 Bayer matrix.
float TfxFadeThreshold() {
    uvec2 p = uvec2(gl_FragCoord.xy) & 3u;
    uint x = p.x ^ p.y;
    uint v = (x & 1u) << 3u | (p.y & 1u) << 2u | (x & 2u) | (p.y & 2u) >> 1u;
    return (float(v) + 0.5) / 16.0;
}
