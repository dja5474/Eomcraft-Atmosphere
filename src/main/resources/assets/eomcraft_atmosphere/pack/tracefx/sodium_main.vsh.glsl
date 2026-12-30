
void main() {
    _vert_init();
    uvec3 section = uvec3(_draw_id) >> uvec3(5u, 0u, 2u) & uvec3(7u, 3u, 7u);
    tfxPosition = _vert_position + u_RegionOffset + vec3(section) * 16.0;
    tfxUv = _vert_tex_diffuse_coord_bias * u_TexCoordShrink + _vert_tex_diffuse_coord;
    // Sodium notes on which side of a corner its face does not lie.
    tfxInward = -_vert_tex_diffuse_coord_bias;
    tfxMaterial = _material_params;
    // Same space as the camera-relative positions of the other shaders, without the bobbing.
    tfxPlayer = (gbufferModelViewInverse * (tfx_ModelViewMatrix * vec4(tfxPosition, 1.0))).xyz;
    TfxLookupBlock(tfxUv, vec3(0.0), tfxPlayer);
    tfx_traceMain();
    // Sodium insists on finding these uniforms.
    if (u_FogShape == 77777) {
        gl_Position += texelFetch(u_LightTex, ivec2(0), 0);
    }
}
