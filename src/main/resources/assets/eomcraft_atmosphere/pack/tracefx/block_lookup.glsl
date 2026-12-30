// Works out which block a chunk vertex belongs to from the texture under it, see BlockIds.java. Iris passes the same
// two values as vertex attributes.
#include "/tracefx/voxels.glsl"
uniform usampler2D tfxAtlasInfo;

vec2 mc_Entity = vec2(0.0);
vec4 at_midBlock = vec4(0.0);
// From a corner to the middle of its face, in pixels of the atlas. Corners lie on the border to the next texture.
vec2 tfxInward = vec2(0.0);

void TfxLookupBlock(vec2 uv, vec3 normal, vec3 player) {
    ivec2 size = textureSize(tfxAtlasInfo, 0);
    uvec4 info = texelFetch(tfxAtlasInfo, clamp(ivec2(floor(uv * vec2(size) + tfxInward * 0.25)), ivec2(0), size - 1), 0);
    float id = float(info.r & 255u);
    id = id > 0.0 ? id + 9999.0 : 0.0;
    vec2 inSprite = vec2(1.0);
    if (info.a != 0u) {
        inSprite = (uv * vec2(size) * 4.0 - vec2(info.gb)) / (vec2(info.a & 255u, info.a >> 8u) * 4.0);
    }

    // Position inside the wrapped world, relative to the block of the camera so it stays exact.
    vec3 local = player + tfxCameraFract;
    vec3 center = floor(local - normal * 0.01) + 0.5;
    if (id == 10010.0) {
        float height = fract(local.y + 0.004) - 0.004;
        if (abs(height) < 0.01) {
            height = inSprite.y < 0.45 ? 1.0 : 0.0;
        }
        center.y = local.y - height + 0.5;
    } else if ((id >= 10001.0 && id <= 10009.0) || (id >= 10012.0 && id <= 10016.0) || id == 10018.0) {
        if (normal == vec3(0.0)) {
            // Unknown side: the plant bends as a whole with the wind at each corner.
            center.xz = local.xz;
        } else if (abs(normal.y) < 0.5) {
            vec2 side = vec2(normal.z, -normal.x);
            float width = abs(abs(side.x) - abs(side.y)) < 0.1 ? 1.2728 : 1.0;
            center.xz = local.xz - normalize(side) * ((inSprite.x - 0.5) * width) - normal.xz * 0.01;
        }
        center.y = local.y + inSprite.y - 0.5;
        if ((TfxVoxel(ivec3(floor(local)) + tfxCameraBlock) & TFX_POTTED) != 0u) {
            id = 10004.0;
        }
    }
    mc_Entity = vec2(id, -1.0);
    at_midBlock = vec4((center - local) * 64.0, float(info.r >> 8u));
}
