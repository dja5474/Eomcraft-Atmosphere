#include "/lib/settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const vec2 workGroupsRender = vec2(0.25, 0.25);

#if CLOUD_STYLE > 0 && RC_DEBUG != 6
layout(rgba16f) uniform image2D colorimg15;

uniform float viewWidth;
uniform float viewHeight;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform int isEyeInWater;
uniform vec3 cameraPosition;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;

#include "/lib/common/overworld.glsl"
#include "/lib/atmosphere/cloud_shapes.glsl"
#endif

void main() {
#if CLOUD_STYLE > 0 && RC_DEBUG != 6
    ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
    ivec2 pixel = cell * 4 + 2;
    if (any(greaterThanEqual(cell * 4, ivec2(viewWidth, viewHeight)))) {
        return;
    }
    vec2 covers = vec2(0.0);
    float reach = 0.0;
    if (IsOverworldSky() && isEyeInWater != 1) {
        vec2 uv = (vec2(pixel) + 0.5) / vec2(viewWidth, viewHeight);
        vec4 viewNear = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, -1.0, 1.0);
        vec3 ray = normalize(mat3(gbufferModelViewInverse) * (viewNear.xyz / viewNear.w));
#if CLOUD_STYLE == 2
        float low = float(CLOUD_HEIGHT);
#ifdef CLOUD_SECOND_LAYER
        float high = float(CLOUD_HEIGHT) * 1.4;
#else
        float high = float(CLOUD_HEIGHT) + STORY_CLOUD_HEIGHT;
#endif
#else
        float low = float(CLOUD_HEIGHT) - ANIME_SLAB_BELOW;
#ifdef CLOUD_SECOND_LAYER
        float high = float(CLOUD_HEIGHT) * 1.4 + float(CLOUD_HEIGHT) * float(CLOUD_SPREAD) * 0.5 + ANIME_SLAB_ABOVE;
#else
        float high = float(CLOUD_HEIGHT) + float(CLOUD_HEIGHT) * float(CLOUD_SPREAD) + ANIME_SLAB_ABOVE;
#endif
#endif
        if (!(cameraPosition.y < low && ray.y <= 0.0) && !(cameraPosition.y > high && ray.y >= 0.0)) {
            covers = CloudCovers(ray, reach);
        }
    }
    float absent = (covers.x > 0.0 ? 0.0 : 1.0) + (covers.y > 0.0 ? 0.0 : 2.0);
    ivec2 rawCell = cell + ivec2((int(viewWidth) + 3) / 4, 0);
    imageStore(colorimg15, rawCell, vec4(1.0 - (1.0 - covers.x) * (1.0 - covers.y), absent, reach, reach));
#endif
}
