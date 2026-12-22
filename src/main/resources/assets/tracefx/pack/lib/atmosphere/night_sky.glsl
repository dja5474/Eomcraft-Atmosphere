#ifndef NIGHT_SKY_GLSL
#define NIGHT_SKY_GLSL

#include "/lib/common/sun_path.glsl"

uniform sampler2D nightSky;

vec3 StarFrame(vec3 worldDir) {
    vec3 sun = SunPathUntilt(SunPathSun());
    vec3 dir = SunPathUntilt(worldDir);
    float theta = atan(-sun.x, sun.y);
    float c = cos(theta);
    float s = sin(theta);
    return vec3(dir.z, dir.y * c - dir.x * s, -dir.y * s - dir.x * c);
}

vec3 StarDirection(float lon, float lat) {
    return vec3(sin(lat), cos(lat) * cos(lon), cos(lat) * sin(lon));
}

uint StarHash(ivec2 texel) {
    uvec2 u = uvec2(texel);
    uint h = u.x * 0x8da6b343u ^ u.y * 0xd8163841u;
    h ^= h >> 16u;
    h *= 0x7feb352du;
    h ^= h >> 15u;
    h *= 0x846ca68bu;
    h ^= h >> 16u;
    return h;
}

vec3 NightSkyArt(vec3 worldDir, float night, float pixelAngle) {
    vec3 star = StarFrame(worldDir);
    float lat = asin(clamp(star.x, -1.0, 1.0));
    float lon = atan(star.z, star.y);
    ivec2 size = textureSize(nightSky, 0);
    vec2 map = vec2(lon / 6.2831853 + 0.5, lat / 3.1415927 + 0.5) * vec2(size);
    ivec2 texel = ivec2(floor(map));
    texel.x = (texel.x % size.x + size.x) % size.x;
    texel.y = clamp(texel.y, 0, size.y - 1);
    vec4 art = texelFetch(nightSky, texel, 0);

    vec3 color = vec3(0.0);
    if (art.g > 0.0) {
        vec3 hazeTint = mix(vec3(0.42, 0.52, 0.80), vec3(0.72, 0.52, 0.62), step(0.5, art.b));
        color += hazeTint * (art.g * 0.12);
    }
    float level = floor(art.r * 3.0 + 0.5);
    if (level > 0.0) {
        uint h = StarHash(texel);
        vec2 jitter = (vec2(uvec2(h, h >> 8u) & 255u) / 255.0 - 0.5) * 0.4;
        float lonC = ((float(texel.x) + 0.5 + jitter.x) / float(size.x) - 0.5) * 6.2831853;
        float latC = ((float(texel.y) + 0.5 + jitter.y) / float(size.y) - 0.5) * 3.1415927;
        float pixels = distance(star, StarDirection(lonC, latC)) / pixelAngle;
        float radius = level < 1.5 ? 0.75 : (level < 2.5 ? 1.25 : 1.9);
        if (pixels < radius) {
            float brightness = level < 1.5 ? 0.45 : (level < 2.5 ? 0.75 : 1.0);
            float twinkler = float((h >> 16u) & 255u) / 255.0;
            if (twinkler > 0.6) {
                float tick = floor(frameTimeCounter * 1.5 + twinkler * 7.0);
                brightness *= fract(twinkler * 13.0 + tick * 0.618) < 0.25 ? 0.5 : 1.0;
            }
            float warm = step(0.5, float((h >> 24u) & 255u) / 255.0);
            color += mix(vec3(0.85, 0.90, 1.00), vec3(1.00, 0.94, 0.84), warm) * brightness;
        }
    }
    return color * (night * smoothstep(-0.04, 0.16, worldDir.y));
}

#if METEOR_INTERVAL > 0
const float METEOR_LIFE = 0.9;

vec3 Meteor(vec3 worldDir, float night, float pixelAngle) {
    float age = mod(frameTimeCounter, float(METEOR_INTERVAL));
    if (age >= METEOR_LIFE) {
        return vec3(0.0);
    }
    uint h = StarHash(ivec2(int(floor(frameTimeCounter / float(METEOR_INTERVAL))), 71));
    float azimuth = float(h & 1023u) / 1023.0 * 6.2831853;
    float elevation = mix(0.35, 1.15, float((h >> 10u) & 1023u) / 1023.0);
    vec3 start = vec3(cos(elevation) * cos(azimuth), sin(elevation), cos(elevation) * sin(azimuth));
    vec3 side = normalize(cross(start, vec3(0.0, 1.0, 0.0)));
    float lean = float((h >> 20u) & 1023u) / 1023.0 * 2.0 - 1.0;
    vec3 travel = normalize(side * lean + vec3(0.0, -0.7, 0.0));
    travel = normalize(travel - start * dot(travel, start));
    float head = age / METEOR_LIFE;
    vec3 p0 = normalize(start + travel * (0.45 * max(head - 0.30, 0.0)));
    vec3 p1 = normalize(start + travel * (0.45 * head));
    vec3 seg = p1 - p0;
    float s = clamp(dot(worldDir - p0, seg) / max(dot(seg, seg), 1.0e-8), 0.0, 1.0);
    float pixels = distance(worldDir, p0 + seg * s) / pixelAngle;
    if (pixels >= 0.8 + 0.6 * s) {
        return vec3(0.0);
    }
    float brightness = floor((0.3 + 0.7 * s) * 3.0 + 0.5) / 3.0;
    return vec3(0.92, 0.96, 1.00) * (brightness * night);
}
#endif

#endif
