#ifndef DUST_PUFFS_GLSL
#define DUST_PUFFS_GLSL

#include "/lib/common/hash.glsl"
#include "/lib/common/biome_tint.glsl"
#include "/lib/common/wind_source.glsl"
#include "/lib/common/sun_path.glsl"
#include "/lib/atmosphere/dust_event.glsl"
#include "/lib/atmosphere/sandstorm.glsl"
#include "/lib/atmosphere/atmosphere_art.glsl"
#include "/lib/atmosphere/ground_map.glsl"

uniform sampler3D dustPuffVolume;

const float PUFF_CELL = 4.0;
const float PUFF_SIZE = 1.55;
const float PUFF_WRAP = 1024.0;
const float PUFF_NEAR = 1.2;
const float PUFF_REACH = 28.0;
const float PUFF_SHOWN = 0.75;
const int PUFF_STEPS = 18;
const int PUFF_SLOTS = 2;
const float PUFF_PERIOD = 1.6;
const float PUFF_GRID = 32.0;
const float PUFF_MODELS = 8.0;
const float PUFF_VOXEL = 1.275 / 32.0;
const float PUFF_RANGE = 10.0;
const float PUFF_SINK = 0.1;
const float PUFF_TOP = 1.4;
const float PUFF_TEXEL = 1.0 / 16.0;
const int PUFF_TRACE_STEPS = 24;

struct PuffLayer {
    vec2 drift;
    float density;
    float clock;
};

struct DustPuff {
    float t;
    float tone;
    float alpha;
    uint ground;
    vec3 playerPos;
};

struct PuffShape {
    vec3 foot;
    vec2 axisX;
    vec2 axisZ;
    vec2 lean;
    float size;
    float cut;
    float thin;
    float slice;
};

float PuffGround(vec2 playerXZ, out uint word) {
    vec2 local = playerXZ + fract(cameraPosition.xz) + 64.0;
    word = GroundMapAt(local);
    if (word == 0u) {
        return -1.0e4;
    }
    float nearTop = float(word >> 17u) / 16.0;
    vec2 base = floor(local - 0.5);
    vec2 f = local - 0.5 - base;
    float sum = 0.0;
    float weightSum = 0.0;
    for (int i = 0; i < 4; i++) {
        vec2 corner = vec2(i & 1, i >> 1);
        uint cornerWord = GroundMapAt(base + corner + 0.5);
        float top = float(cornerWord >> 17u) / 16.0;
        if (cornerWord == 0u || abs(top - nearTop) > 1.01) {
            continue;
        }
        vec2 weight = mix(1.0 - f, f, corner);
        sum += weight.x * weight.y * top;
        weightSum += weight.x * weight.y;
    }
    float top = weightSum > 0.0 ? sum / weightSum : nearTop;
    return top - 64.0 - cameraPosition.y;
}

float PuffSample(vec3 q, float slice) {
    q.z += slice;
    return textureLod(dustPuffVolume, q / vec3(PUFF_GRID, PUFF_GRID, PUFF_GRID * (PUFF_MODELS + 1.0)), 0.0).r;
}

float PuffDistance(vec3 playerPos, PuffShape s) {
    vec3 local = playerPos - s.foot;
    local.xz -= s.lean * max(local.y, 0.0);
    local /= s.size;
    vec3 q = vec3(dot(local.xz, s.axisX), local.y, dot(local.xz, s.axisZ)) + vec3(0.5 * PUFF_GRID, 0.0, 0.5 * PUFF_GRID);
    vec3 inside = clamp(q, vec3(0.5), vec3(PUFF_GRID - 0.5));
    float d = (PuffSample(inside, s.slice) * 2.0 - 1.0) * PUFF_RANGE + s.cut + length(q - inside);
    if (s.thin > 0.0) {
        d += s.thin * (0.4 + 1.2 * PuffSample(inside, PUFF_MODELS * PUFF_GRID));
    }
    return d * s.size;
}

vec3 PuffNormal(vec3 playerPos, PuffShape s) {
    float e = 2.0 * s.size;
    const vec3 a = vec3(1.0, -1.0, -1.0);
    const vec3 b = vec3(-1.0, -1.0, 1.0);
    const vec3 c = vec3(-1.0, 1.0, -1.0);
    const vec3 d = vec3(1.0, 1.0, 1.0);
    return normalize(a * PuffDistance(playerPos + a * e, s) + b * PuffDistance(playerPos + b * e, s)
                   + c * PuffDistance(playerPos + c * e, s) + d * PuffDistance(playerPos + d * e, s));
}

float PuffTone(vec3 normal, float height) {
    vec3 sun = SunPathSun();
    vec3 light = sun.y > -0.08 ? sun : -sun;
    float lit = dot(normal, light) * 0.8 + normal.y * 0.25 - 0.15 * (1.0 - clamp(height * 1.4, 0.0, 1.0));
    return lit > 0.45 ? 1.10 : (lit > 0.10 ? 1.02 : (lit > -0.25 || height > 0.45 ? 0.92 : 0.82));
}

PuffShape PuffShapeAt(vec2 anchor, float ground, float age, uint h, vec2 windDir) {
    PuffShape s;
    float grow = 1.0 - min(age * 2.0, 1.0);
    float birth = 1.0 - min(age / 0.18, 1.0);
    float fade = max(age * 2.0 - 1.0, 0.0);
    float scale = 1.0 - 0.45 * grow * grow;
    s.size = PUFF_VOXEL * scale;
    s.foot = vec3(anchor.x, ground - PUFF_SINK * scale + 0.15 * age, anchor.y);
    s.lean = windDir * (0.18 * age);
    s.cut = birth * birth * PUFF_RANGE + pow(fade, 5.0) * 12.0;
    s.thin = pow(fade, 1.6) * 8.0;
    s.slice = float((h >> 24u) & 7u) * PUFF_GRID;
    uint turn = h >> 27u;
    vec2 flip = vec2((turn & 1u) != 0u ? -1.0 : 1.0, (turn & 2u) != 0u ? -1.0 : 1.0);
    bool swap = (turn & 4u) != 0u;
    s.axisX = swap ? vec2(0.0, flip.y) : vec2(flip.x, 0.0);
    s.axisZ = swap ? vec2(flip.x, 0.0) : vec2(0.0, flip.y);
    return s;
}

bool DustPuffWalk(vec3 dir, float reach, PuffLayer layer, vec2 windDir, inout DustPuff puff) {
    vec3 eye = gbufferModelViewInverse[3].xyz;
    vec3 right = gbufferModelViewInverse[0].xyz;
    vec3 up = gbufferModelViewInverse[1].xyz;
    vec3 forward = -gbufferModelViewInverse[2].xyz;
    vec2 shift = mod(cameraPosition.xz, PUFF_WRAP) - mod(layer.drift, PUFF_WRAP);
    vec2 origin = eye.xz + shift;
    vec2 d = dir.xz;
    vec2 safe = vec2(abs(d.x) < 1.0e-6 ? 1.0e-6 : d.x, abs(d.y) < 1.0e-6 ? 1.0e-6 : d.y);
    vec2 inv = 1.0 / safe;
    ivec2 cellStep = ivec2(sign(safe));
    vec2 tDelta = PUFF_CELL * abs(inv);
    ivec2 cell = ivec2(floor(origin / PUFF_CELL));
    vec2 tNext = ((vec2(cell) + step(0.0, safe)) * PUFF_CELL - origin) * inv;
    reach = min(min(reach, PUFF_REACH), 10.0 / max(dir.y, 0.01));
    bool found = false;
    for (int i = 0; i < PUFF_STEPS; i++) {
        ivec2 key = cell & 255;
        uint offsets = HashBits(ivec3(key, 0));
        for (int slot = 0; slot < PUFF_SLOTS; slot++) {
            float phase = layer.clock / PUFF_PERIOD + float((offsets >> uint(8 * slot)) & 255u) / 256.0;
            float life = floor(phase);
            float age = (phase - life) / PUFF_SHOWN;
            if (age >= 1.0) {
                continue;
            }
            uint h = HashBits(ivec3(key, slot + 8 * ((int(life) & 0xFFFF) + 1)));
            if (float(h & 255u) >= 256.0 * layer.density) {
                continue;
            }
            vec2 jitter = vec2(uvec2(h >> 8u, h >> 16u) & 255u) / 255.0;
            vec2 anchor = (vec2(cell) + 0.5) * PUFF_CELL + (jitter - 0.5) * (PUFF_CELL - PUFF_SIZE) - shift;
            vec2 low = (anchor - 0.5 * PUFF_SIZE - eye.xz) * inv;
            vec2 high = (anchor + 0.5 * PUFF_SIZE - eye.xz) * inv;
            float enter = max(min(low.x, high.x), min(low.y, high.y));
            float leave = min(max(low.x, high.x), max(low.y, high.y));
            if (enter >= leave || leave <= PUFF_NEAR || enter >= min(reach, puff.t)) {
                continue;
            }
            uint word;
            float ground = PuffGround(anchor, word);
            if (word == 0u) {
                continue;
            }
            vec3 middle = vec3(anchor.x, ground + 0.5, anchor.y) - eye;
            float depth = dot(middle, forward);
            vec3 ray = dir;
            if (depth > 0.5) {
                vec3 offset = dir * (depth / dot(dir, forward)) - middle;
                vec2 square = (floor(vec2(dot(offset, right), dot(offset, up)) / PUFF_TEXEL) + 0.5) * PUFF_TEXEL;
                ray = normalize(middle + right * square.x + up * square.y);
            }
            vec3 safeRay = mix(ray, vec3(1.0e-6), lessThan(abs(ray), vec3(1.0e-6)));
            vec3 t0 = (vec3(anchor.x - 0.5 * PUFF_SIZE, ground - PUFF_SINK, anchor.y - 0.5 * PUFF_SIZE) - eye) / safeRay;
            vec3 t1 = (vec3(anchor.x + 0.5 * PUFF_SIZE, ground + PUFF_TOP, anchor.y + 0.5 * PUFF_SIZE) - eye) / safeRay;
            vec3 tLow = min(t0, t1);
            vec3 tHigh = max(t0, t1);
            float t = max(max(max(tLow.x, tLow.y), tLow.z), PUFF_NEAR);
            float end = min(min(min(tHigh.x, tHigh.y), tHigh.z), min(reach, puff.t));
            if (t >= end) {
                continue;
            }
            PuffShape s = PuffShapeAt(anchor, ground, age, h, windDir);
            float dist = 1.0;
            for (int k = 0; k < PUFF_TRACE_STEPS; k++) {
                dist = PuffDistance(eye + ray * t, s);
                if (dist < 0.002) {
                    break;
                }
                t += dist * 0.9;
                if (t >= end) {
                    break;
                }
            }
            if (dist > 0.02 || t >= end) {
                continue;
            }
            t += dist;
            vec3 hit = eye + ray * t;
            puff.t = t;
            puff.tone = PuffTone(PuffNormal(hit, s), (hit.y - ground) * PUFF_VOXEL / s.size);
            puff.alpha = 1.0 - smoothstep(PUFF_REACH * 0.6, PUFF_REACH, t);
            puff.ground = word;
            puff.playerPos = hit;
            found = true;
        }
        if (min(tNext.x, tNext.y) >= min(reach, puff.t)) {
            break;
        }
        if (tNext.x < tNext.y) {
            cell.x += cellStep.x;
            tNext.x += tDelta.x;
        } else {
            cell.y += cellStep.y;
            tNext.y += tDelta.y;
        }
    }
    return found;
}

vec3 DustGrade(vec3 albedo) {
    vec3 warm = albedo * vec3(1.0 + 0.12 * float(DESERT_DUST_WARMTH), 1.0, 1.0 - 0.20 * float(DESERT_DUST_WARMTH));
    float luma = dot(warm, vec3(0.2126, 0.7152, 0.0722));
    return max(mix(vec3(luma), warm, float(DESERT_DUST_SATURATION)), 0.0) * float(DESERT_DUST_BRIGHTNESS);
}

vec3 DustPuffAlbedo(DustPuff puff) {
    vec3 ramp = mix(AtmosphereRamp(RAMP_DUST_DESERT, 0.5), AtmosphereRamp(RAMP_DUST_BADLANDS, 0.5),
                    clamp(airBiomeBadlands, 0.0, 1.0));
    vec3 ground = GroundMapSand(puff.ground) ? GroundMapColor(puff.ground) : ramp;
    return DustGrade(mix(ramp, ground, float(DESERT_DUST_GROUND_COLOR)));
}

#endif
