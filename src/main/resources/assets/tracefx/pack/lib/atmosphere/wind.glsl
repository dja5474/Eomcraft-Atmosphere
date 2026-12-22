#ifndef WIND_GLSL
#define WIND_GLSL

#include "/lib/atmosphere/sandstorm.glsl"
#include "/lib/atmosphere/atmosphere_art.glsl"

const vec2 WIND_CELL = vec2(14.0, 3.0);

uniform sampler2D windStreaks;

float WindSprite(float along, float across, float pick, float pixelSize, float footprint) {
    if (across <= 0.0 || across >= 1.0) {
        return 0.0;
    }
    ivec2 size = textureSize(windStreaks, 0);
    float rows = float(size.y) / 4.0;
    vec2 texel = vec2(along * float(size.x), (floor(pick * 4.0) + across) * rows);
    vec4 sprite = texelFetch(windStreaks, ivec2(min(texel, vec2(size) - 1.0)), 0);
    return sprite.a * sprite.r * min(pixelSize * 1.5 / max(footprint, 1.0e-4), 1.0);
}

uint WindHashBits(ivec3 cell) {
    uvec3 u = uvec3(cell);
    uint h = u.x * 0x8da6b343u ^ u.y * 0xd8163841u ^ u.z * 0xcb1ab31fu;
    h ^= h >> 16u;
    h *= 0x7feb352du;
    h ^= h >> 15u;
    h *= 0x846ca68bu;
    h ^= h >> 16u;
    return h;
}

float WindHash(ivec3 cell) {
    return float(WindHashBits(cell) >> 8u) / 16777215.0;
}

float WindStreaksOnPlane(vec3 rayDir, float surfaceDistance, float planeOffset, int plane,
                         float pixelAngle, float time, float scale) {
    if (abs(rayDir.y) < 1.0e-3) {
        return 0.0;
    }
    float dist = planeOffset / rayDir.y;
    if (dist < 6.0 || dist > min(surfaceDistance, 30.0)) {
        return 0.0;
    }
    vec2 p = cameraPosition.xz + rayDir.xz * dist;
    vec2 flow = vec2(dot(p, WIND_DIRECTION) - time * 9.0,
                     dot(p, vec2(-WIND_DIRECTION.y, WIND_DIRECTION.x)));
    vec2 cellSize = WIND_CELL * scale;
    ivec2 cell = ivec2(floor(flow / cellSize));
    vec2 local = flow - vec2(cell) * cellSize;
    float chosen = WindHash(ivec3(cell, plane));
    if (chosen > 0.09) {
        return 0.0;
    }
    float phase = fract(time / 7.0 + WindHash(ivec3(cell, plane + 8)));
    float life = smoothstep(0.0, 0.06, phase) * smoothstep(0.32, 0.18, phase);
    if (life <= 0.0) {
        return 0.0;
    }
    float streakLength = mix(4.0, 9.0, WindHash(ivec3(cell, plane + 16))) * scale;
    float s = (local.x - cellSize.x * 0.5) / streakLength + 0.5;
    if (s <= 0.0 || s >= 1.0) {
        return 0.0;
    }
    float footprint = dist * pixelAngle / max(abs(rayDir.y), 0.08);
    float lane = (0.4 + 2.2 * WindHash(ivec3(cell, plane + 24))) * scale;
    float spriteHeight = 0.9 * scale;
    float line = WindSprite(s, (local.y - lane) / spriteHeight + 0.5, chosen / 0.09,
                            spriteHeight / (float(textureSize(windStreaks, 0).y) / 4.0), footprint);
    return line * life * smoothstep(6.0, 10.0, dist) * (1.0 - smoothstep(18.0, 30.0, dist));
}

#if defined WEATHER_SANDSTORM || defined WEATHER_BLIZZARD
float WindSandStreaks(vec3 rayDir, float surfaceDistance, float storm) {
    float time = 2.0 * frameTimeCounter;
    float pixelAngle = 2.0 / (abs(gbufferProjection[1][1]) * viewHeight);
    int lowest = int(ceil((cameraPosition.y - 1.62) / 0.6));
    float coverage = 0.0;
    for (int k = 0; k < 3; k++) {
        int plane = lowest + k;
        float offset = float(plane) * 0.6 - cameraPosition.y;
        coverage = max(coverage, WindStreaksOnPlane(rayDir, surfaceDistance, offset, plane & 1023,
                                                    pixelAngle, time, 0.5));
    }
    return coverage * storm;
}

float StormGrains(vec3 rayDir, float surfaceDistance, float storm) {
    float pixelAngle = 2.0 / (abs(gbufferProjection[1][1]) * viewHeight);
    vec3 eye = gbufferModelViewInverse[3].xyz;
    vec3 drift = vec3(WIND_DIRECTION.x, 0.0, WIND_DIRECTION.y) * (4.0 * frameTimeCounter);
    vec3 origin = 2.0 * (cameraPosition - drift);
    vec3 base = floor(origin);
    vec3 rest = origin - base;
    float grain = 0.0;
    for (int i = 0; i < 2; i++) {
        vec3 cell = floor(rest + 2.0 * (eye + rayDir * (i == 0 ? 4.0 : 7.0)));
        uint h = WindHashBits(ivec3(base + cell));
        if (float(h & 255u) >= 230.0 * storm) {
            continue;
        }
        vec3 jitter = vec3(uvec3(h >> 8u, h >> 13u, h >> 18u) & 31u) / 31.0;
        vec3 toGrain = 0.5 * (cell + jitter - rest) - eye;
        float along = dot(toGrain, rayDir);
        if (along <= 0.0 || along >= surfaceDistance) {
            continue;
        }
        float miss = length(toGrain - rayDir * along) / (along * pixelAngle);
        float radius = (h & (1u << 23u)) != 0u ? 1.0 : 0.5;
        grain = max(grain, 1.0 - smoothstep(radius - 0.25, radius + 0.25, miss));
    }
    return grain;
}
#endif

#endif
