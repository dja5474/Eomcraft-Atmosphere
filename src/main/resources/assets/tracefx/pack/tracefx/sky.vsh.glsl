out vec3 viewPosition;
out vec4 vertexColor;

void main() {
    vec2 corner = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2) * 2.0 - 1.0;
    vec4 view = gbufferProjectionInverse * vec4(corner, 0.0, 1.0);
    viewPosition = view.xyz / view.w;
    vertexColor = vec4(1.0);
    gl_Position = vec4(corner, 1.0, 1.0);
}
