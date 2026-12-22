#include "/tracefx/fx/common.glsl"

// A row of lava blocks: the first one, and how many there are.
layout(location = 0) in ivec4 row;

out vec2 place;
out vec3 fromCamera;

void main() {
    vec2 corner = Corner() * vec2(float(row.w), 1.0);
    vec3 at = vec3(row.xyz - cameraBlock) - cameraFract + vec3(corner.x, 8.0 / 9.0 + 0.002, corner.y);
    // Starts over every 4096 blocks to stay exact far away from the middle of the world.
    place = vec2(row.xz & 4095) + corner;
    fromCamera = at;
    gl_Position = viewProj * vec4(at, 1.0);
    // The rest of the way in front of the lava itself, more with the distance.
    gl_Position.z -= 0.00004 * gl_Position.w;
}
