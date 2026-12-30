
void main() {
    _vert_init();
    uvec3 section = uvec3(tfxSection) >> uvec3(5u, 0u, 2u) & uvec3(7u, 3u, 7u);
    tfxPosition = _vert_position + u_RegionOffset + vec3(section) * 16.0;
    tfxMaterial = tfxMaterialBits;
    // The bits are left empty in formats with exact positions.
    uint side = tfxMaterial >> 3u;
    tfxInward = side == 0u ? vec2(0.0) : vec2(side & 3u, side >> 2u & 3u) - 2.0;
    // Undoes the rounding, which lets the edge of a face show a line of the next texture, or a gap where that is empty.
    tfxUv = tfxBlockUv + tfxInward * (0.5 / 32768.0);
    // Same space as the camera-relative positions of the other shaders, without the bobbing.
    tfxPlayer = (gbufferModelViewInverse * (tfx_ModelViewMatrix * vec4(tfxPosition, 1.0))).xyz;
    TfxLookupBlock(tfxUv, vec3(0.0), tfxPlayer);
    tfx_traceMain();
    // Sodium insists on finding these uniforms.
    if (u_FogShape == 77777) {
        gl_Position += texelFetch(u_LightTex, ivec2(0), 0);
    }
}
