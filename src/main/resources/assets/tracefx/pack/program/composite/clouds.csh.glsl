#include "/lib/settings.glsl"
#include "/lib/post/kit_settings.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
const vec2 workGroupsRender = vec2(0.5, 0.5);

#ifdef SCENE_CLOUDS_COMPUTE
layout(rgba8) uniform image2D colorimg14;

uniform sampler2D colortex0;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
uniform float viewWidth;
uniform float viewHeight;
uniform float far;
uniform float fogEnd;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform vec3 sunPosition;
uniform vec3 upPosition;
uniform vec3 cameraPosition;
uniform vec3 fogColor;
uniform vec3 skyColor;

#ifdef OUTLINE_PARTICLES
#define OUTLINE_DEPTH_TEXTURE depthtex0
#else
#define OUTLINE_DEPTH_TEXTURE depthtex1
#endif

#include "/lib/common/biome_tint.glsl"
#include "/lib/atmosphere/sandstorm.glsl"
#include "/lib/water/water.glsl"
#include "/lib/outline/outline.glsl"
#include "/lib/atmosphere/atmosphere.glsl"
#endif

void main() {
#ifdef SCENE_CLOUDS_COMPUTE
    ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
    ivec2 halfSize = max(ivec2(floor(vec2(viewWidth, viewHeight) * 0.5)), ivec2(1));
    if (cell.x >= halfSize.x || cell.y >= halfSize.y) {
        return;
    }
    if (!IsOverworldSky() || isEyeInWater == 1) {
        return;
    }
    ivec2 base = cell * 2;
    int layers = CloudMaskLayers(base);
    if (layers == 0) {
        return;
    }
    ivec2 maxPix = max(ivec2(int(viewWidth), int(viewHeight)) - 1, ivec2(0));
    float d0 = ReadSurfaceDepth(base);
    float d1 = ReadSurfaceDepth(min(base + ivec2(1, 0), maxPix));
    float d2 = ReadSurfaceDepth(min(base + ivec2(0, 1), maxPix));
    float d3 = ReadSurfaceDepth(min(base + ivec2(1, 1), maxPix));
    float depth = max(max(d0, d1), max(d2, d3));
    bool sky = depth >= SKY_DEPTH;
    vec2 uv = (vec2(base) + 1.0) / vec2(viewWidth, viewHeight);
    vec4 viewRay4 = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, -1.0, 1.0);
    vec3 rayDirection = normalize(mat3(gbufferModelViewInverse) * (viewRay4.xyz / viewRay4.w));
    float terrainDist = 1.0e20;
    if (!sky) {
        vec3 view = ReconstructViewPosition(base, depth);
        terrainDist = length(view);
        float minCloudY = float(CLOUD_HEIGHT) - 4.0 - (terrainDist * terrainDist) * (0.5 / CLOUD_PLANET_RADIUS);
        float hitY = cameraPosition.y + (gbufferModelViewInverse * vec4(view, 1.0)).y;
        if (cameraPosition.y < minCloudY && hitY < minCloudY) {
            imageStore(colorimg14, cell, vec4(0.0));
            return;
        }
    }
    vec4 clouds;
    vec4 high;
    CloudLayers(rayDirection, terrainDist, layers, CloudMaskReach(base), clouds, high);
    float cover = 1.0 - (1.0 - clouds.a) * (1.0 - high.a);
    if (cover <= 0.0) {
        imageStore(colorimg14, cell, vec4(0.0));
        return;
    }
    vec3 premul = high.rgb * (high.a * (1.0 - clouds.a)) + clouds.rgb * clouds.a;
    vec3 combined = premul / cover;
    imageStore(colorimg14, cell, vec4(clamp(combined * 0.5, 0.0, 1.0), clamp(cover, 0.0, 1.0)));
#endif
}
