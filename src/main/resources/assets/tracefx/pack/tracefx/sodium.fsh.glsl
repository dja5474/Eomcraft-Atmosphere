uniform vec4 u_FogColor;
uniform float u_FogStart;
uniform float u_FogEnd;
in vec3 tfxPlayer;
flat in uint tfxMaterial;

vec3 TfxFaceNormal() {
    vec3 n = normalize(cross(dFdx(tfxPlayer), dFdy(tfxPlayer)));
    if (dot(n, tfxPlayer) > 0.0) {
        n = -n;
    }
    vec3 a = abs(n);
    return max(a.x, max(a.y, a.z)) > 0.96 ? sign(n) * step(vec3(0.96), a) : n;
}

float TfxCutoff() {
    uint bits = (tfxMaterial >> 1u) & 3u;
    return bits == 0u ? -1.0 : bits == 3u ? 1.0 : 0.1;
}

vec4 TfxBlockTexture(sampler2D tex, vec2 uv) {
    return texture(tex, uv, (tfxMaterial & 1u) != 0u ? 0.0 : -4.0);
}

vec4 TfxKeepUniforms(vec4 value) {
    return u_FogStart == 77777.0 && u_FogEnd == 77777.0 ? u_FogColor : value;
}
