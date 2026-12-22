#include "/lib/settings.glsl"
#include "/lib/lighting/shadows.glsl"
#include "/tracefx/records.glsl"

// Fills the sun's depth map by following one ray per texel through the block grid.
uniform sampler2D tfxAtlas;
#ifdef TFX_COLOR_PASS
layout(location = 0) out vec4 glassColor;
#endif

vec4 TfxTexel(TfxRecord record, vec2 uv) {
    vec2 low = unpackUnorm2x16(record.uv0);
    vec2 high = unpackUnorm2x16(record.uv1);
    return textureLod(tfxAtlas, mix(low, high, clamp(uv, 0.002, 0.998)), 0.0);
}

vec2 TfxFaceUv(vec3 local, vec3 normal) {
    if (normal.y > 0.5) {
        return local.xz;
    }
    return normal.x > 0.5 ? vec2(local.z, 1.0 - local.y) : vec2(local.x, 1.0 - local.y);
}

// Distance along the ray to the block's shape, or -1.
float TfxHit(TfxRecord record, vec3 origin, vec3 dir, vec3 inverse, out vec4 texel) {
    texel = vec4(1.0);
    uint kind = record.head & 15u;
    if (kind == TFX_CROSS) {
        float nearest = -1.0;
        for (int i = 0; i < 2; i++) {
            float s = i == 0 ? 1.0 : -1.0;
            float slope = dir.x - s * dir.z;
            if (abs(slope) < 1.0e-5) {
                continue;
            }
            float t = ((i == 0 ? 0.0 : 1.0) - origin.x + s * origin.z) / slope;
            vec3 p = origin + dir * t;
            if (p.x < 0.1 || p.x > 0.9 || p.y < 0.0 || p.y > 1.0 || (nearest >= 0.0 && t > nearest)) {
                continue;
            }
            if (TfxTexel(record, vec2(p.x, 1.0 - p.y)).a >= 0.1) {
                nearest = max(t, 0.0);
            }
        }
        return nearest;
    }
    bool cutout = kind == TFX_CUTOUT;
    int count = int((record.head >> 4u) & 15u);
    float nearest = -1.0;
    for (int i = 0; i < count; i++) {
        vec3 low = kind == TFX_CUBE ? vec3(0.0) : TfxBoxMin(record.boxes[i]);
        vec3 high = kind == TFX_CUBE ? vec3(1.0) : TfxBoxMax(record.boxes[i]);
        vec3 a = (low - origin) * inverse;
        vec3 b = (high - origin) * inverse;
        vec3 enter = min(a, b);
        vec3 leave = max(a, b);
        float t0 = max(enter.x, max(enter.y, enter.z));
        float t1 = min(leave.x, min(leave.y, leave.z));
        if (t1 < t0 || t1 < 0.0) {
            continue;
        }
        if (cutout) {
            vec3 p = origin + dir * t0;
            vec4 first = TfxTexel(record, TfxFaceUv(p, vec3(equal(enter, vec3(t0)))));
            if (first.a < 0.1) {
                p = origin + dir * t1;
                first = TfxTexel(record, TfxFaceUv(p, vec3(equal(leave, vec3(t1)))));
                if (first.a < 0.1) {
                    continue;
                }
                t0 = t1;
            }
            texel = first;
        }
        if (nearest < 0.0 || t0 < nearest) {
            nearest = max(t0, 0.0);
        }
    }
    return nearest;
}

bool TfxCasts(uint head) {
#ifdef TFX_COLOR_PASS
    return (head & TFX_TRANSLUCENT) != 0u;
#else
    if ((head & TFX_TRANSLUCENT) != 0u) {
        return false;
    }
#ifndef LEAF_SHADOWS
    if ((head & TFX_LEAVES) != 0u) {
        return false;
    }
#endif
#ifndef PLANT_SHADOWS
    if ((head & TFX_PLANT) != 0u) {
        return false;
    }
#endif
#ifndef ENTITY_SHADOWS
    if ((head & TFX_BLOCK_ENTITY) != 0u) {
        return false;
    }
#endif
    return true;
#endif
}

// Undoes the shadow projection, down to positions in the grid.
vec3 ShadowClipToGrid(vec3 clip) {
    vec3 view = (shadowProjectionInverse * vec4(clip, 1.0)).xyz;
#if SUN_SEASONS > 0
    mat3 rotation = mat3(tfxShadowView);
    view = rotation * SunPathFromIris(view * rotation);
#endif
    return (tfxShadowToGrid * vec4(view, 1.0)).xyz;
}

vec2 UndoDistortion(vec2 d) {
#ifdef SHADOW_SIMPLE
    return 0.2 * d / max(1.0 - 0.8 * abs(d), 1.0e-4);
#else
    float r = length(d);
    return d * ((1.0 - SHADOW_DISTORT_BIAS) / max(1.0 - SHADOW_DISTORT_BIAS * r, 1.0e-4));
#endif
}

void main() {
    gl_FragDepth = 1.0;
#ifdef TFX_COLOR_PASS
    float solid = texelFetch(shadowtex1, ivec2(gl_FragCoord.xy), 0).r;
    gl_FragDepth = solid;
    glassColor = vec4(1.0);
#endif
    vec2 clip = UndoDistortion(gl_FragCoord.xy / float(shadowMapResolution) * 2.0 - 1.0);
    if (any(greaterThan(abs(clip), vec2(1.0)))) {
        return;
    }
    vec3 start = ShadowClipToGrid(vec3(clip, -1.0));
    vec3 span = ShadowClipToGrid(vec3(clip, 1.0)) - start;
    float total = length(span);
    vec3 dir = span / total;
    dir = mix(dir, vec3(1.0e-6), lessThan(abs(dir), vec3(1.0e-6)));
    vec3 inverse = 1.0 / dir;
    vec3 positive = step(vec3(0.0), dir);

    vec3 a = -start * inverse;
    vec3 b = (vec3(TFX_GRID) - start) * inverse;
    vec3 enter = min(a, b);
    vec3 leave = max(a, b);
    float t = max(max(enter.x, max(enter.y, enter.z)), 0.0) + 1.0e-3;
    float end = min(min(leave.x, min(leave.y, leave.z)), total);
    for (int i = 0; i < 512 && t < end; i++) {
        ivec3 cell = ivec3(floor(start + dir * t));
        if (any(lessThan(cell, ivec3(0))) || any(greaterThanEqual(cell, TFX_GRID))) {
            break;
        }
        ivec3 block = cell + tfxGridMin;
        if (!TfxSectionFilled(block)) {
            vec3 edge = (vec3((cell >> 4) * 16) + positive * 16.0 - start) * inverse;
            t = max(min(edge.x, min(edge.y, edge.z)), t) + 1.0e-3;
            continue;
        }
        uint index = texelFetch(tfxVoxels, block & (TFX_GRID - 1), 0).r & 0xFFFFu;
        if (index != 0u && TfxCasts(tfxRecords[index].head)) {
            vec4 texel;
            float hit = TfxHit(tfxRecords[index], start + dir * t - vec3(cell), dir, inverse, texel);
            if (hit >= 0.0) {
                float depth = ShadowDistortion(vec3(0.0, 0.0, (t + hit) / total * 2.0 - 1.0)).z * 0.5 + 0.5;
#ifdef TFX_COLOR_PASS
                if (depth < solid) {
                    gl_FragDepth = depth;
                    glassColor = texel;
                }
#else
                gl_FragDepth = depth;
#endif
                return;
            }
        }
        vec3 edge = (vec3(cell) + positive - start) * inverse;
        t = max(min(edge.x, min(edge.y, edge.z)), t) + 1.0e-3;
    }
}
