#ifndef CLOUD_SHAPES_GLSL
#define CLOUD_SHAPES_GLSL

#include "/lib/atmosphere/atmosphere_art.glsl"
#include "/lib/common/world_time.glsl"

const float CLOUD2D_CELL = 12.0;
#if CLOUD_STYLE == 3
const float CLOUD_RENDER_DISTANCE = 2048.0;
#else
const float CLOUD_RENDER_DISTANCE = 4000.0;
#endif
const vec2 CLOUD_WIND = vec2(1.706667, 0.0);
const vec2 CLOUD_HIGH_WIND = vec2(0.853333, 0.426667);
const vec2 CLOUD_ANIME_HIGH_WIND = vec2(1.706667, 1.706667);
const float CLOUD_PLANET_RADIUS = 8000.0;
const float CLOUD_FADE_SECONDS = 0.75;
const float CLOUD2D_MORPH_SHARE = 0.08;

float CloudBend(vec3 rayDirection) {
    return dot(rayDirection.xz, rayDirection.xz) / (2.0 * CLOUD_PLANET_RADIUS);
}

float CloudRayY(vec3 rayDirection, float bend, float t) {
    return cameraPosition.y + (rayDirection.y + bend * t) * t;
}

bool CloudRoots(vec3 rayDirection, float bend, float y, out vec2 roots) {
    float c = cameraPosition.y - y;
    float disc = rayDirection.y * rayDirection.y - 4.0 * bend * c;
    if (disc < 0.0) {
        return false;
    }
    float q = -0.5 * (rayDirection.y + (rayDirection.y < 0.0 ? -sqrt(disc) : sqrt(disc)));
    q = q < 0.0 ? min(q, -1.0e-12) : max(q, 1.0e-12);
    float rootA = q / max(bend, 1.0e-12);
    float rootB = c / q;
    roots = vec2(min(rootA, rootB), max(rootA, rootB));
    return true;
}

float CloudPlaneHit(vec3 rayDirection, float bend, float y) {
    bool below = cameraPosition.y < y;
    vec2 roots;
    if ((below ? rayDirection.y <= 0.0 : rayDirection.y >= 0.0) || !CloudRoots(rayDirection, bend, y, roots)) {
        return -1.0;
    }
    return below ? roots.y : roots.x;
}

bool CloudSlabSpan(vec3 rayDirection, float bend, float low, float high, out float tStart, out float tEnd) {
    vec2 roots;
    if (cameraPosition.y < low) {
        if (rayDirection.y <= 0.0) {
            return false;
        }
        CloudRoots(rayDirection, bend, low, roots);
        tStart = roots.y;
        CloudRoots(rayDirection, bend, high, roots);
        tEnd = roots.y;
        return true;
    }
    if (cameraPosition.y > high) {
        if (rayDirection.y >= 0.0 || !CloudRoots(rayDirection, bend, high, roots)) {
            return false;
        }
        tStart = roots.x;
        tEnd = roots.y;
        if (CloudRoots(rayDirection, bend, low, roots)) {
            tEnd = roots.x;
        }
        return true;
    }
    tStart = 0.0;
    if (rayDirection.y < 0.0 && CloudRoots(rayDirection, bend, low, roots)) {
        tEnd = roots.x;
    } else {
        CloudRoots(rayDirection, bend, high, roots);
        tEnd = roots.y;
    }
    return true;
}

uniform sampler2D cloudMap;
uniform sampler2D cloudDissolve;
uniform float cloudRainTrail;

float CloudMorphTime() {
    return (float(worldDay) * 1200.0 + float(worldTime) / 20.0) * float(CLOUD_MORPH_SPEED);
}

float CloudCoverageShift() {
    return (float(CLOUD_COVERAGE) - 1.0) * 0.16;
}

vec2 Cloud2DMapShape(vec2 cells, float clump) {
    ivec2 size = textureSize(cloudMap, 0);
    float t = CloudMorphTime() * CLOUD2D_MORPH_SHARE / 40.0;
    vec2 shift = floor(t) * vec2(7.0, 3.0) + clump;
    float a = texelFetch(cloudMap, ArtTexel(cells + shift, size), 0).r;
    float b = texelFetch(cloudMap, ArtTexel(cells + shift + vec2(7.0, 3.0), size), 0).r;
    float f = fract(t);
    return vec2(mix(a, b, smoothstep(0.0, 1.0, f)), (b - a) * 6.0 * f * (1.0 - f));
}

vec2 Cloud2DMarginRate(vec2 cells, float clump, float bias) {
    vec2 shape = Cloud2DMapShape(cells, clump);
    float speed = float(CLOUD_MORPH_SPEED) * CLOUD2D_MORPH_SHARE;
    float phase = dot(cells, vec2(0.41, 0.27)) - frameTimeCounter * speed * 0.872665;
    float margin = shape.x - (0.56 - cloudRainTrail * 0.20 + bias + 0.022 * sin(phase) - CloudCoverageShift());
    float rate = abs(shape.y * speed / 40.0 + 0.019199 * speed * cos(phase)
                     + (rainStrength - cloudRainTrail) * 1.386294);
    return vec2(margin, rate * CLOUD_FADE_SECONDS);
}

float Cloud2DFade(vec2 marginRate, float threshold) {
    return clamp(1.0 + (marginRate.x - threshold) / max(marginRate.y, 1.0e-6), 0.0, 1.0);
}

float Cloud2DCoverage(vec2 cells, float clump, float bias) {
    return Cloud2DFade(Cloud2DMarginRate(cells, clump, bias), 0.0);
}

float Cloud2DSwell(vec2 cells) {
    return 4.0 * (0.5 + 0.5 * sin(dot(cells, vec2(0.23, 0.17)) - frameTimeCounter * 0.549779));
}

float CloudDissolve(vec3 cloudPos, int face) {
    vec2 uv = face == 1 ? cloudPos.xz : (face == 0 ? cloudPos.zy : cloudPos.xy);
    ivec2 size = textureSize(cloudDissolve, 0);
    return texelFetch(cloudDissolve, ArtTexel(uv * float(size.x) / CLOUD2D_CELL, size), 0).r;
}

#if CLOUD_STYLE == 2
const float STORY_CLOUD_HEIGHT = 10.0;
const int STORY_CLOUD_STEPS = 40;

float StoryCloudMarch(vec3 rayDirection, float slabLow, float slabHigh, float terrainDist,
                      float clump, vec2 wind, out int face) {
    face = 1;
    float tStart;
    float tEnd;
    if (!CloudSlabSpan(rayDirection, CloudBend(rayDirection), slabLow, slabHigh, tStart, tEnd)) {
        return -1.0;
    }
    tEnd = min(min(tEnd, terrainDist), CLOUD_RENDER_DISTANCE / max(length(rayDirection.xz), 1.0e-3));
    if (tEnd <= tStart) {
        return -1.0;
    }

    vec2 origin = cameraPosition.xz + wind * frameTimeCounter;
    vec2 d = vec2(abs(rayDirection.x) < 1.0e-6 ? 1.0e-6 : rayDirection.x,
                  abs(rayDirection.z) < 1.0e-6 ? 1.0e-6 : rayDirection.z);
    vec2 invD = 1.0 / d;
    ivec2 stepCell = ivec2(sign(d));
    ivec2 cell = ivec2(floor((origin + d * tStart) / CLOUD2D_CELL));
    vec2 tNext = ((vec2(cell) + max(vec2(stepCell), 0.0)) * CLOUD2D_CELL - origin) * invD;
    vec2 tDelta = CLOUD2D_CELL * abs(invD);
    float tEnter = tStart;
    bool skip = tStart <= 0.0;
    for (int i = 0; i < STORY_CLOUD_STEPS; i++) {
        float presence = skip ? 0.0 : Cloud2DCoverage(vec2(cell), clump, 0.0);
        if (presence >= 1.0) {
            return tEnter;
        }
        if (presence > 0.0) {
            vec3 entry = vec3(origin.x + rayDirection.x * tEnter,
                              CloudRayY(rayDirection, CloudBend(rayDirection), tEnter) - slabLow,
                              origin.y + rayDirection.z * tEnter);
            if (presence > CloudDissolve(entry, face)) {
                return tEnter;
            }
        }
        skip = false;
        if (min(tNext.x, tNext.y) >= tEnd) {
            break;
        }
        if (tNext.x < tNext.y) {
            cell.x += stepCell.x;
            tEnter = tNext.x;
            tNext.x += tDelta.x;
            face = 0;
        } else {
            cell.y += stepCell.y;
            tEnter = tNext.y;
            tNext.y += tDelta.y;
            face = 2;
        }
    }
    return -1.0;
}
#elif CLOUD_STYLE == 3
uniform sampler3D animeCloudVolume;
uniform sampler2D animeCloudLayout;

const float ANIME_TEXEL = 2.5;
const vec3 ANIME_GRID = vec3(96.0, 48.0, 96.0);
const float ANIME_MODELS = 8.0;
const float ANIME_RANGE = 12.0;
const float ANIME_SURFACE = 0.15;
const int ANIME_TRACE_STEPS = 32;
const float ANIME_BIG_CELL = 768.0;
const float ANIME_SMALL_CELL = 384.0;
const int ANIME_BIG_CELLS = 8;
const int ANIME_SMALL_CELLS = 16;
const float ANIME_SLAB_BELOW = 4.0;
const float ANIME_SLAB_ABOVE = 340.0;
const int ANIME_STEPS = 10;
const float ANIME_COVER_SHARE = 0.7;
const float ANIME_RAIN_SHARE = 0.3;
const float ANIME_HIGH_SHARE = 0.4;
const float ANIME_GROW_BAND = 0.06;
const float ANIME_MORPH_SECONDS = 11.5;
const float ANIME_MORPH_VOXELS = 0.5;

struct AnimeSetup {
    float cover;
    vec2 morph;
};

struct AnimeHit {
    float t;
    vec3 normal;
    float height;
    float blob;
    float fade;
};

AnimeSetup AnimeSetupFor(bool highLayer) {
    AnimeSetup s;
    s.cover = float(ANIME_CLOUD_COVERAGE) * ANIME_COVER_SHARE + rainStrength * ANIME_RAIN_SHARE;
    s.cover *= highLayer ? ANIME_HIGH_SHARE : 1.0;
    float turn = float(CLOUD_MORPH_SPEED) > 0.0 ? fract(CloudMorphTime() / ANIME_MORPH_SECONDS) * 6.2831853 : 0.0;
    s.morph = vec2(cos(turn), sin(turn));
    return s;
}

float AnimeDistance(vec3 q, float model) {
    q.z += model * ANIME_GRID.z;
    return (textureLod(animeCloudVolume, q / (ANIME_GRID * vec3(1.0, 1.0, ANIME_MODELS)), 0.0).r * 2.0 - 1.0) * ANIME_RANGE;
}

void AnimeTryCloud(vec3 rayDirection, vec2 place, vec4 data, vec4 more, float altitude, float spread, AnimeSetup s, inout AnimeHit hit) {
    float width = more.r * 1020.0;
    float voxel = width / ANIME_GRID.x;
    vec3 size = ANIME_GRID * voxel;
    float flat2 = dot(place, place);
    vec3 corner = vec3(place.x - width * 0.5, altitude + more.g * spread - cameraPosition.y - flat2 / (2.0 * CLOUD_PLANET_RADIUS), place.y - width * 0.5);
    vec3 middle = corner + size * 0.5;
    vec3 right = gbufferModelViewInverse[0].xyz;
    vec3 up = gbufferModelViewInverse[1].xyz;
    vec3 forward = -gbufferModelViewInverse[2].xyz;
    float depth = dot(middle, forward);
    vec3 ray = rayDirection;
    if (depth > 1.0) {
        vec3 offset = rayDirection * (depth / dot(rayDirection, forward)) - middle;
        float texelSize = ANIME_TEXEL * (depth < 100.0 ? (depth < 50.0 ? 0.25 : 0.5) : 1.0);
        vec2 texel = (floor(vec2(dot(offset, right), dot(offset, up)) / texelSize) + 0.5) * texelSize;
        ray = normalize(middle + right * texel.x + up * texel.y);
    }
    vec3 inverse = 1.0 / ray;
    vec3 t0 = corner * inverse;
    vec3 t1 = (corner + size) * inverse;
    vec3 tLow = min(t0, t1);
    vec3 tHigh = max(t0, t1);
    float t = max(max(max(tLow.x, tLow.y), tLow.z), 0.0);
    float end = min(min(min(tHigh.x, tHigh.y), tHigh.z), hit.t);
    if (t >= end) {
        return;
    }

    int info = int(data.b * 255.0 + 0.5);
    int turnBits = info >> 3;
    vec3 from = -corner / voxel;
    vec3 along = ray / voxel;
    if ((turnBits & 1) != 0) {
        from.x = ANIME_GRID.x - from.x;
        along.x = -along.x;
    }
    if ((turnBits & 2) != 0) {
        from.z = ANIME_GRID.z - from.z;
        along.z = -along.z;
    }
    if ((turnBits & 4) != 0) {
        from.xz = from.zx;
        along.xz = along.zx;
    }
    float model = float(info & 7);
    vec3 entry = from + along * t;
    float wave = dot(vec2(sin(entry.x * 0.13 + more.b * 6.2831853), cos(entry.z * 0.11 + more.b * 6.2831853)), s.morph);
    float cut = (1.0 - clamp((s.cover - data.a) / ANIME_GROW_BAND, 0.0, 1.0)) * ANIME_RANGE + ANIME_MORPH_VOXELS * (1.0 + wave);
    float dist = ANIME_RANGE;
    for (int i = 0; i < ANIME_TRACE_STEPS; ++i) {
        dist = AnimeDistance(from + along * t, model) + cut;
        if (dist < ANIME_SURFACE) {
            break;
        }
        t += dist * voxel;
        if (t >= end) {
            return;
        }
    }
    if (dist > 1.0) {
        return;
    }
    t += dist * voxel;
    vec3 q = from + along * t;
    const float reach = 2.0;
    vec3 n = vec3(1.0, -1.0, -1.0) * AnimeDistance(q + vec3(1.0, -1.0, -1.0) * reach, model)
           + vec3(-1.0, -1.0, 1.0) * AnimeDistance(q + vec3(-1.0, -1.0, 1.0) * reach, model)
           + vec3(-1.0, 1.0, -1.0) * AnimeDistance(q + vec3(-1.0, 1.0, -1.0) * reach, model)
           + vec3(1.0, 1.0, 1.0) * AnimeDistance(q + vec3(1.0, 1.0, 1.0) * reach, model);
    if ((turnBits & 4) != 0) {
        n.xz = n.zx;
    }
    if ((turnBits & 2) != 0) {
        n.z = -n.z;
    }
    if ((turnBits & 1) != 0) {
        n.x = -n.x;
    }
    hit.t = t;
    hit.normal = normalize(n);
    hit.height = q.y / ANIME_GRID.y;
    hit.blob = more.g;
    hit.fade = smoothstep(0.06, 0.25, t / width);
}

void AnimeGridMarch(vec3 rayDirection, vec2 origin, float tStart, float tEnd, float cellSize, ivec2 table, int cells, ivec2 tile,
                    float altitude, float spread, AnimeSetup s, int steps, inout AnimeHit hit) {
    vec2 d = vec2(abs(rayDirection.x) < 1.0e-6 ? 1.0e-6 : rayDirection.x, abs(rayDirection.z) < 1.0e-6 ? 1.0e-6 : rayDirection.z);
    vec2 invD = 1.0 / d;
    ivec2 stepDir = ivec2(sign(d));
    ivec2 cell = ivec2(floor((origin + d * (tStart + 0.004)) / cellSize));
    vec2 tNext = (vec2(cell + max(stepDir, ivec2(0))) * cellSize - origin) * invD;
    vec2 span = cellSize * abs(invD);
    float t = tStart;
    for (int i = 0; i < steps && t < min(tEnd, hit.t); ++i) {
        ivec2 at = table + ((cell + tile) & (cells - 1));
        vec4 data = texelFetch(animeCloudLayout, at, 0);
        if (data.a < s.cover) {
            vec4 more = texelFetch(animeCloudLayout, at + ivec2(32, 0), 0);
            AnimeTryCloud(rayDirection, (vec2(cell) + data.rg) * cellSize - origin, data, more, altitude, spread, s, hit);
        }
        if (tNext.x < tNext.y) {
            t = tNext.x;
            tNext.x += span.x;
            cell.x += stepDir.x;
        } else {
            t = tNext.y;
            tNext.y += span.y;
            cell.y += stepDir.y;
        }
    }
}

bool AnimeCloudMarch(vec3 rayDirection, float terrainDist, float altitude, vec2 wind, ivec2 tile,
                     float spread, int steps, AnimeSetup s, vec2 reach, out AnimeHit hit) {
    hit.t = 1.0e20;
    hit.normal = vec3(0.0, 0.0, 1.0);
    hit.height = 1.0;
    hit.blob = 0.0;
    hit.fade = 1.0;
    if (s.cover <= 0.0) {
        return false;
    }
    float tStart;
    float tEnd;
    float bend = CloudBend(rayDirection);
    if (!CloudSlabSpan(rayDirection, bend, altitude - ANIME_SLAB_BELOW, altitude + spread + ANIME_SLAB_ABOVE, tStart, tEnd)) {
        return false;
    }
    tStart = max(tStart, reach.x);
    float flatShare = max(length(rayDirection.xz), 1.0e-3);
    float maxHit = min(terrainDist, CLOUD_RENDER_DISTANCE / flatShare);
    hit.t = maxHit;
    tEnd = min(min(tEnd, reach.y), maxHit);
    if (tEnd <= tStart) {
        return false;
    }
    vec2 origin = cameraPosition.xz + wind * frameTimeCounter;
    AnimeGridMarch(rayDirection, origin, tStart, tEnd, ANIME_SMALL_CELL, ivec2(0, 0), ANIME_SMALL_CELLS, tile, altitude, spread, s, steps, hit);
    AnimeGridMarch(rayDirection, origin, tStart, tEnd, ANIME_BIG_CELL, ivec2(ANIME_SMALL_CELLS, 0), ANIME_BIG_CELLS, tile, altitude, spread, s, steps, hit);
    return hit.t < maxHit;
}
#endif

float CloudDistanceFade(vec3 rayDirection, float t) {
    return 1.0 - smoothstep(CLOUD_RENDER_DISTANCE * 0.55, CLOUD_RENDER_DISTANCE, t * length(rayDirection.xz));
}

vec2 CloudCovers(vec3 rayDirection, out float reach) {
    float altitude = float(CLOUD_HEIGHT);
    vec2 covers = vec2(0.0);
    reach = 0.0;
#if CLOUD_STYLE == 2
    int face;
    float t = StoryCloudMarch(rayDirection, altitude, altitude + STORY_CLOUD_HEIGHT, 1.0e20, 96.0, CLOUD_WIND, face);
    if (t >= 0.0) {
        covers.x = 0.85 * CloudDistanceFade(rayDirection, t);
    }
#ifdef CLOUD_SECOND_LAYER
    float planeDist = CloudPlaneHit(rayDirection, CloudBend(rayDirection), altitude * 1.4);
    if (planeDist > 0.0) {
        vec2 place = cameraPosition.xz + rayDirection.xz * planeDist + CLOUD_HIGH_WIND * frameTimeCounter;
        covers.y = 0.40 * float(CLOUD_OPACITY) * Cloud2DCoverage(floor(place / CLOUD2D_CELL), 128.0, 0.07)
                 * CloudDistanceFade(rayDirection, planeDist);
    }
#endif
#else
    AnimeHit hit;
    if (AnimeCloudMarch(rayDirection, 1.0e20, altitude, CLOUD_WIND, ivec2(0), altitude * float(CLOUD_SPREAD),
                        ANIME_STEPS, AnimeSetupFor(false), vec2(-1.0, 1.0e20), hit)) {
        covers.x = hit.fade * CloudDistanceFade(rayDirection, hit.t);
        reach = hit.t;
    }
#ifdef CLOUD_SECOND_LAYER
    if (AnimeCloudMarch(rayDirection, 1.0e20, altitude * 1.4, CLOUD_ANIME_HIGH_WIND, ivec2(23, 41),
                        altitude * float(CLOUD_SPREAD) * 0.5, ANIME_STEPS, AnimeSetupFor(true), vec2(-1.0, 1.0e20), hit)) {
        covers.y = 0.85 * hit.fade * CloudDistanceFade(rayDirection, hit.t);
    }
#endif
#endif
    return covers;
}

#endif
