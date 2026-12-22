#include "/lib/settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const vec2 workGroupsRender = vec2(0.5, 0.5);

#ifdef SHORE_MAP_ACTIVE
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;
uniform vec3 eyePosition;

#include "/lib/water/water.glsl"
#define SHORE_MAP_WRITER
#include "/lib/water/shore_map.glsl"

vec3 ShorePlayerPosition(ivec2 pixel, float depth) {
    vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
    vec4 view = gbufferProjectionInverse * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
    return mat3(gbufferModelViewInverse) * (view.xyz / view.w) + gbufferModelViewInverse[3].xyz;
}

void ShorePlayerContact() {
    ivec2 column = ivec2(floor(eyePosition.xz));
    float surface = float(ShoreMapWaterLevel(column)) + SHORE_SURFACE_HEIGHT;
    if (surface < eyePosition.y - 1.7 || surface > eyePosition.y + 0.2) {
        return;
    }
    ivec2 quarter = ivec2(floor(eyePosition.xz * 4.0));
    for (int k = 0; k < 9; k++) {
        ShoreContactStore(quarter + ivec2(k % 3 - 1, k / 3 - 1));
    }
}
#endif

void main() {
#ifdef SHORE_MAP_ACTIVE
#ifdef WATER_WAKES
    if (gl_GlobalInvocationID.xy == uvec2(0)) {
        ShorePlayerContact();
    }
#endif
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy) * 2 + ivec2(frameCounter & 1, (frameCounter >> 1) & 1);
    if (pixel.x >= int(viewWidth) || pixel.y >= int(viewHeight)) {
        return;
    }
    float solidDepth = texelFetch(depthtex1, pixel, 0).r;
    if (solidDepth < 0.56) {
        return;
    }
    float frontDepth = texelFetch(depthtex0, pixel, 0).r;
    ivec3 cameraBlock = ivec3(floor(cameraPosition));
    if (frontDepth < solidDepth) {
        if (IsWaterSurface(texelFetch(colortex3, pixel, 0))) {
            vec3 local = ShorePlayerPosition(pixel, frontDepth) + fract(cameraPosition);
            vec2 edge = abs(local.xz - round(local.xz));
            if (min(edge.x, edge.y) > 0.01) {
                ivec3 block = cameraBlock + ivec3(floor(local - vec3(0.0, 0.02, 0.0)));
                ShoreMapStore(block.xz, block.y, true);
            }
        }
        return;
    }
    if (solidDepth >= 1.0) {
        return;
    }
    float mask = texelFetch(colortex2, pixel, 0).a;
    if (mask > 0.445 && mask < 0.47) {
#ifdef WATER_WAKES
        vec3 local = ShorePlayerPosition(pixel, solidDepth) + fract(cameraPosition);
        ivec3 block = cameraBlock + ivec3(floor(local));
        float aboveWater = float(cameraBlock.y) + local.y
                         - (float(ShoreMapWaterLevel(block.xz)) + SHORE_SURFACE_HEIGHT);
        if (aboveWater > -0.15 && aboveWater < 0.25) {
            ShoreContactStore(cameraBlock.xz * 4 + ivec2(floor(local.xz * 4.0)));
        }
#endif
        return;
    }
    if (mask > 0.02) {
        return;
    }
#if WATER_STYLE != 1
    vec3 ground = ShorePlayerPosition(pixel, solidDepth);
    vec3 onGrid = ground + fract(cameraPosition);
    float distanceTo = length(ground);
    vec3 offFace = abs(onGrid - round(onGrid));
    float tolerance = 0.002 + 2.0e-6 * distanceTo * distanceTo;
    float nearest = min(offFace.x, min(offFace.y, offFace.z));
    float middle = max(min(offFace.x, offFace.y), min(max(offFace.x, offFace.y), offFace.z));
    if (nearest >= tolerance || middle <= 0.03) {
        return;
    }
    ivec3 block = cameraBlock + ivec3(floor(onGrid + ground / distanceTo * 0.02));
    ShoreMapSolid(block, offFace.y == nearest && ground.y < 0.0);
#endif
#endif
}
