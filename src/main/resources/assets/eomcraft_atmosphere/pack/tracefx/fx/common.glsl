// Shared by the weather, portal and End effects. They run outside of Trace, so they have uniforms of their own.
uniform mat4 viewProj;
uniform float time;
uniform vec3 cameraFract;
uniform ivec3 cameraBlock;

const float TAU = 6.2831853;

uvec3 Mix(uvec3 v) {
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.z;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    v ^= v >> 16u;
    v.x += v.y * v.z;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    return v;
}

vec3 Random(int a, int b, int c) {
    return vec3(Mix(uvec3(a, b, c)) >> 8u) / 16777216.0;
}

vec2 Corner() {
    return vec2(gl_VertexID & 1, gl_VertexID >> 1);
}
