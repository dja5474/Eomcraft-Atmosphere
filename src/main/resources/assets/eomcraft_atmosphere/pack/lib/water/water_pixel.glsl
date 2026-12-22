#ifndef WATER_PIXEL_GLSL
#define WATER_PIXEL_GLSL

uniform sampler2D waterPixel;

const float PIXEL_WATER_FPS = 6.4;

const int PIXEL_MID = 2;
const int PIXEL_SHALLOW = 3;
const int PIXEL_LIGHT = 4;
const int PIXEL_HIGHLIGHT = 5;
const int PIXEL_SPARKLE = 6;
const int PIXEL_FOAM = 7;
const int PIXEL_FOAM_SHADE = 8;

uint PixelWaterHash(ivec3 p) {
    uvec3 u = uvec3(p);
    uint h = u.x * 0x8da6b343u ^ u.y * 0xd8163841u ^ u.z * 0xcb1ab31fu;
    h ^= h >> 16u;
    h *= 0x7feb352du;
    h ^= h >> 15u;
    h *= 0x846ca68bu;
    h ^= h >> 16u;
    return h;
}

float PixelWaterRandom(uint h) {
    return float(h & 1023u) / 1024.0;
}

int PixelWaterShape(ivec2 atlasTexel) {
    vec4 texel = texelFetch(waterPixel, atlasTexel, 0);
    return texel.a < 0.5 ? 0 : int(texel.r * 3.0 + 0.5);
}

vec3 PixelWaterTone(int tone, float daylight, float sunset) {
    vec3 night = texelFetch(waterPixel, ivec2(tone, 280), 0).rgb;
    vec3 dusk = texelFetch(waterPixel, ivec2(tone, 281), 0).rgb;
    vec3 day = texelFetch(waterPixel, ivec2(tone, 282), 0).rgb;
    return mix(mix(night, day, daylight), dusk, sunset);
}

float PixelWaterSunset(float sunElevation) {
    return smoothstep(-0.18, -0.02, sunElevation) * (1.0 - smoothstep(0.06, 0.28, sunElevation));
}

ivec2 PixelWaterTexel(vec3 worldPos) {
    return ivec2(floor(worldPos.xz * 16.0));
}

vec3 PixelWaterTexelCenter(ivec2 texel, float surfaceY) {
    vec2 xz = (vec2(texel) + 0.5) / 16.0;
    return vec3(xz.x, surfaceY, xz.y);
}

int PixelWaterWaves(ivec2 texel, int frame, ivec2 lod) {
    int tileFrame = (frame >> 2) & 3;
    ivec2 tile = ivec2(128 * (tileFrame & 1), 128 * (tileFrame >> 1));
    ivec2 grid = ivec2(texel.x >> lod.x, texel.y >> lod.y);
    return PixelWaterShape(tile + ((grid + ivec2(frame / 10, frame / 15)) & 127));
}

int PixelWaterRings(ivec2 texel, int frame, float chance) {
    ivec2 cell = texel >> 4;
    ivec2 side = ivec2(greaterThanEqual(texel & 15, ivec2(8))) * 2 - 1;
    int shape = 0;
    for (int k = 0; k < 4; k++) {
        ivec2 neighbor = cell + ivec2(k & 1, k >> 1) * side;
        int t = frame + int(PixelWaterHash(ivec3(neighbor, 7)) & 7u);
        uint drop = PixelWaterHash(ivec3(neighbor, t >> 3));
        if (PixelWaterRandom(drop) >= chance) {
            continue;
        }
        ivec2 center = neighbor * 16 + 4 + (ivec2(drop >> 10u, drop >> 14u) & 7);
        ivec2 local = texel - center + 8;
        if (all(greaterThanEqual(local, ivec2(0))) && all(lessThan(local, ivec2(16)))) {
            shape = max(shape, PixelWaterShape(ivec2(16 * (t & 7), 256) + local));
        }
    }
    return shape;
}

int PixelWaterSparkles(ivec2 texel, int frame, float glint, int lod) {
    ivec2 grid = texel >> lod;
    ivec2 cell = grid >> 3;
    int t = frame + int(PixelWaterHash(ivec3(cell, 31 + lod)) & 7u);
    uint star = PixelWaterHash(ivec3(cell, (t >> 3) + 4096 * (lod + 1)));
    if (PixelWaterRandom(star) >= glint * 0.16) {
        return 0;
    }
    ivec2 center = cell * 8 + 2 + (ivec2(star >> 10u, star >> 13u) & 3);
    ivec2 local = grid - center + 3;
    if (any(lessThan(local, ivec2(0))) || any(greaterThan(local, ivec2(7)))
        || (lod > 0 && local != ivec2(3))) {
        return 0;
    }
    return PixelWaterShape(ivec2(8 * (t & 7), 272) + local);
}

int PixelWaterFoam(ivec2 texel, int frame, float shore, float minWidth, float detail) {
    float along = sin(float(texel.x) * 0.023 + float(texel.y) * 0.017) * 0.5 + 0.5;
    int step = ((frame >> 2) + int(along * 8.0)) & 7;
    float core = max(float((0x5AF9u >> uint(2 * step)) & 3u), minWidth);
    if (shore < core) {
        return PIXEL_FOAM;
    }
    if (shore >= 9.0 || detail < 0.5) {
        return -1;
    }
    if (shore < core + 1.0) {
        return PIXEL_FOAM_SHADE;
    }
    float ring = float(int((0x03456780u >> uint(4 * step)) & 15u) - 1);
    if (ring > 0.0 && shore >= ring && shore < ring + 1.0 && (PixelWaterHash(ivec3(texel, 3)) & 3u) != 0u) {
        return ring > 4.0 ? PIXEL_FOAM_SHADE : PIXEL_FOAM;
    }
    return -1;
}

vec4 PixelWaterShoreFoam(ivec2 texel, int frame, float shore, float detail, vec2 texelsPerPixel, float daylight,
                         float sunset) {
    int foam = PixelWaterFoam(texel, frame, shore, 0.6 * sqrt(texelsPerPixel.x * texelsPerPixel.y), detail);
    if (foam < 0) {
        return vec4(0.0);
    }
    return vec4(PixelWaterTone(foam, daylight, sunset), foam == PIXEL_FOAM ? 1.0 : 0.90);
}

vec4 PixelWaterTop(ivec2 texel, float time, float shore, float flowness, int flowTone, float daylight,
                   float sunset, float glint, float rain, vec2 texelsPerPixel, float fresnel, float stillness,
                   vec3 tint, out float depthShare) {
    int frame = int(time * PIXEL_WATER_FPS);
    float footprint = max(texelsPerPixel.x, texelsPerPixel.y);
    float detail = 1.0 - smoothstep(0.9, 1.8, footprint);
    float checker = (float((texel.x + texel.y) & 1) - 0.5) * detail;
    int level = int(shore + checker * 2.0 < 10.0);
    float alpha = mix(0.62, 0.95, smoothstep(0.30, 0.85, fresnel));
    int shape = flowTone;
    if (flowness <= 0.5) {
        ivec2 waveLod = clamp(ivec2(floor(log2(max(texelsPerPixel, vec2(1.0))) + 0.25)), ivec2(0), ivec2(5));
        shape = PixelWaterWaves(texel, frame, waveLod);
        if (PixelWaterRandom(PixelWaterHash(ivec3(texel, 11))) < detail) {
            shape = max(shape, PixelWaterRings(texel, frame, 0.03 + rain * 0.12));
        }
#ifdef WATER_PIXEL_VANILLA
        shape = max(shape, flowTone);
#endif
    }
    if (shape > 0) {
        alpha = max(alpha, 0.72 + 0.1 * float(shape));
    }
    int shade = level + shape;
    vec3 near = PixelWaterTone(min(PIXEL_MID + shade, PIXEL_LIGHT), daylight, shape > 0 ? sunset * 0.3 : sunset);
    vec3 far = PixelWaterTone(shade > 0 ? PIXEL_HIGHLIGHT : PIXEL_LIGHT, daylight, sunset);
    float skyFade = smoothstep(0.35, 0.95, fresnel) * float(WATER_PIXEL_SKY) * stillness;
    vec3 color = mix(near, far, skyFade) * tint;
    depthShare = 1.0 - skyFade;
    if (shape == 3) {
        color = PixelWaterTone(PIXEL_HIGHLIGHT, daylight, sunset) * tint;
    }
    int lod = clamp(int(floor(log2(max(footprint, 1.0)))), 0, 4);
    int star = PixelWaterSparkles(texel, frame, glint, lod);
    if (star > 1) {
        color = PixelWaterTone(star == 3 ? PIXEL_SPARKLE : PIXEL_HIGHLIGHT, daylight, sunset);
        alpha = 0.95;
        depthShare = 0.0;
    }
    int foam = PixelWaterFoam(texel, frame, shore, 0.6 * sqrt(texelsPerPixel.x * texelsPerPixel.y), detail);
    if (foam >= 0) {
        color = PixelWaterTone(foam, daylight, sunset);
        alpha = foam == PIXEL_FOAM ? 1.0 : 0.90;
        depthShare = 0.0;
    }
    return vec4(color, alpha);
}

vec4 PixelWaterSide(int flowTone, float daylight, float sunset, vec3 tint) {
    int tone = flowTone == 0 ? PIXEL_MID : (flowTone == 1 ? PIXEL_LIGHT : PIXEL_HIGHLIGHT);
    return vec4(PixelWaterTone(tone, daylight, sunset) * tint, flowTone == 0 ? 0.62 : 0.88);
}

int PixelWaterFlowTone(vec3 texel, vec3 average) {
    const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
    float ratio = dot(texel, luma) / max(dot(average, luma), 0.02);
    int tone = ratio > 1.32 ? 2 : (ratio > 1.10 ? 1 : 0);
    return int(float(tone) * float(WATER_FLOW_STREAKS) + 0.5);
}

#endif
