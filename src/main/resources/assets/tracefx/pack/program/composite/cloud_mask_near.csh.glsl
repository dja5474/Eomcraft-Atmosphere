#include "/lib/settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const vec2 workGroupsRender = vec2(0.25, 0.25);

#if CLOUD_STYLE > 0 && RC_DEBUG != 6
layout(rgba16f) uniform image2D colorimg15;

uniform float viewWidth;
uniform float viewHeight;

shared vec4 tile[10][10];
#endif

void main() {
#if CLOUD_STYLE > 0 && RC_DEBUG != 6
    ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
    ivec2 last = ivec2(ceil(vec2(viewWidth, viewHeight) / 4.0)) - 1;
    ivec2 base = ivec2(gl_WorkGroupID.xy) * 8 - 1;
    int idx = int(gl_LocalInvocationIndex);
    for (int k = idx; k < 100; k += 64) {
        int tx = k % 10;
        int ty = k / 10;
        ivec2 tap = clamp(base + ivec2(tx, ty), ivec2(0), last);
        tile[ty][tx] = imageLoad(colorimg15, tap + ivec2(last.x + 1, 0));
    }
    barrier();
    if (any(greaterThan(cell, last))) {
        return;
    }
    ivec2 local = ivec2(gl_LocalInvocationID.xy) + 1;
    int absent = 3;
    vec2 reach = vec2(1.0e4, 0.0);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec4 other = tile[local.y + y][local.x + x];
            absent &= int(other.g + 0.5);
            if (other.b > 0.0) {
                reach = vec2(min(reach.x, other.b), max(reach.y, other.a));
            }
        }
    }
    imageStore(colorimg15, cell, vec4(tile[local.y][local.x].r, float(absent), reach.y > 0.0 ? reach : vec2(0.0)));
#endif
}
