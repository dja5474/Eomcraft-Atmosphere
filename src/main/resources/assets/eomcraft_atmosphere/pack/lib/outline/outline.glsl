#include "/lib/atmosphere/fog.glsl"
#include "/lib/atmosphere/sandstorm.glsl"
#include "/lib/common/overworld.glsl"

const float SKY_DEPTH = 1.0 - 1.0e-6;
const float NUMERIC_EPSILON = 1.0e-6;
const float SKY_DISTANCE = 1.0e20;

const float OUTLINE_REFERENCE_DISTANCE = 8.0;
const float OUTLINE_REFERENCE_PROJECTION_Y = 1.428;
const float OUTLINE_APPARENT_REFERENCE_DISTANCE = 24.0;

const float DEPTH24_TOLERANCE = 4.0 / 16581375.0;
const float FOREIGN_DEPTH_TOLERANCE = 32.0 / 16581375.0;
const vec3 LUMINANCE_WEIGHTS = vec3(0.2126, 0.7152, 0.0722);

const float MASK_ALPHA_UNOUTLINED = 112.0 / 255.0;
const float MASK_ALPHA_UNOUTLINED_BLOCK = 97.0 / 255.0;
const float MASK_ALPHA_PARTICLE_MIN = 0.10;
const float MASK_ALPHA_PARTICLE_MAX = 0.22;
const float MASK_ALPHA_TRANSLUCENT_OUTLINE_MIN = 0.60;
const float MASK_ALPHA_TRANSLUCENT_OUTLINE_MAX = 0.66;
const float MASK_ALPHA_TRANSLUCENT_MIN = 0.72;
const float MASK_ALPHA_TRANSLUCENT_MAX = 0.79;
const float MASK_ALPHA_OVERLAY_MIN = 0.80;
const float MASK_ALPHA_OVERLAY_MAX = 0.90;

const ivec2 DIAGONAL_A0 = ivec2( 1,  1);
const ivec2 DIAGONAL_A1 = ivec2(-1, -1);
const ivec2 DIAGONAL_B0 = ivec2(-1,  1);
const ivec2 DIAGONAL_B1 = ivec2( 1, -1);

ivec2 MaxScreenPixel() {
    return max(ivec2(int(viewWidth), int(viewHeight)) - ivec2(1), ivec2(0));
}

ivec2 ClampScreenPixel(ivec2 pixel) {
    return clamp(pixel, ivec2(0), MaxScreenPixel());
}

float UnpackDepth24(vec3 encoded) {
    return dot(encoded, vec3(1.0, 1.0 / 255.0, 1.0 / 65025.0));
}

bool IsParticleMask(vec4 mask) {
    return mask.a > MASK_ALPHA_PARTICLE_MIN && mask.a < MASK_ALPHA_PARTICLE_MAX;
}

bool IsTranslucentMask(vec4 mask) {
    return mask.a > MASK_ALPHA_TRANSLUCENT_MIN && mask.a < MASK_ALPHA_TRANSLUCENT_MAX;
}

bool IsOutlinableTranslucentMask(vec4 mask) {
    return mask.a > MASK_ALPHA_TRANSLUCENT_OUTLINE_MIN
        && mask.a < MASK_ALPHA_TRANSLUCENT_OUTLINE_MAX;
}

bool IsOverlayMask(vec4 mask) {
    return mask.a > MASK_ALPHA_OVERLAY_MIN && mask.a < MASK_ALPHA_OVERLAY_MAX;
}

bool IsUnoutlinedMask(vec4 mask) {
    return abs(mask.a - MASK_ALPHA_UNOUTLINED) < 0.5 / 255.0
        || abs(mask.a - MASK_ALPHA_UNOUTLINED_BLOCK) < 0.5 / 255.0;
}

bool IsForeignSurface(vec4 mask, float depth) {
    return depth >= 0.56 && depth < SKY_DEPTH
        && abs(UnpackDepth24(mask.rgb) - depth) > FOREIGN_DEPTH_TOLERANCE;
}

float WithLodDepth(ivec2 tap, float depth) {
#ifdef LOD_TERRAIN
    return LodSurfaceDepth(tap, (vec2(tap) + vec2(0.5)) / vec2(viewWidth, viewHeight), depth);
#else
    return depth;
#endif
}

float ReadOutlineDepth(ivec2 pixel) {
    ivec2 tap = ClampScreenPixel(pixel);
    float depth = WithLodDepth(tap, texelFetch(OUTLINE_DEPTH_TEXTURE, tap, 0).r);
#ifdef OUTLINE_SPRITE_PARTICLES
    vec4 mask = texelFetch(colortex2, tap, 0);
    if (IsParticleMask(mask)) {
        return UnpackDepth24(mask.rgb);
    }
#endif
    return depth;
}

float ReadSurfaceDepth(ivec2 pixel) {
    ivec2 tap = ClampScreenPixel(pixel);
    return WithLodDepth(tap, texelFetch(depthtex0, tap, 0).r);
}

bool WaterCoversPixel(ivec2 pixel, float visibleDepth) {
    vec4 descriptor = texelFetch(colortex3, ClampScreenPixel(pixel), 0);
    if (!HasWaterDescriptor(descriptor)
        || !IsWaterSurface(descriptor)) {
        return false;
    }
    float waterDepth = WaterDescriptorDepth(descriptor);
    return waterDepth <= visibleDepth + DEPTH24_TOLERANCE;
}

bool IsTransparentCenter(vec4 centerMask) {
#ifdef OUTLINE_PARTICLES
    return IsParticleMask(centerMask);
#else
    return false;
#endif
}

float LinearDepthDistance(float depth) {
    if (depth < 0.0) {
        return -depth;
    }
    if (depth >= SKY_DEPTH) {
        return SKY_DISTANCE;
    }

    float ndcDepth = depth * 2.0 - 1.0;
    float denominator = ndcDepth + gbufferProjection[2][2];
    return abs(gbufferProjection[3][2] / max(abs(denominator), NUMERIC_EPSILON));
}

struct OutlineTap {
    bool inside;
    float depth;
};

OutlineTap FetchOutlineTap(ivec2 pixel) {
    OutlineTap t;
    t.inside = pixel == ClampScreenPixel(pixel);
    ivec2 tap = ClampScreenPixel(pixel);
    t.depth = t.inside ? WithLodDepth(tap, texelFetch(OUTLINE_DEPTH_TEXTURE, tap, 0).r) : 0.0;
    return t;
}

float OutlineFlatDepth(float depth) {
#ifdef LOD_TERRAIN
    return 1.0 / max(LinearDepthDistance(depth), NUMERIC_EPSILON);
#else
    return depth >= SKY_DEPTH ? 0.0 : max(abs(depth * 2.0 - 1.0 + gbufferProjection[2][2]), NUMERIC_EPSILON);
#endif
}

bool OutlineAxisIsPlanar(OutlineTap a, OutlineTap b, float flatCenter, float tolerance) {
    if (!a.inside || !b.inside) {
        return true;
    }
    return abs(OutlineFlatDepth(a.depth) + OutlineFlatDepth(b.depth) - 2.0 * flatCenter) <= tolerance * flatCenter;
}

vec3 ReconstructViewPosition(ivec2 pixel, float depth) {
    vec2 uv = (vec2(pixel) + vec2(0.5)) / vec2(viewWidth, viewHeight);
    if (depth < 0.0) {
        vec4 farPoint = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, 1.0, 1.0);
        return normalize(farPoint.xyz / farPoint.w) * -depth;
    }
    vec4 clipPosition = vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec4 viewPosition = gbufferProjectionInverse * clipPosition;
    float w = viewPosition.w;
    if (abs(w) < NUMERIC_EPSILON) {
        w = w < 0.0 ? -NUMERIC_EPSILON : NUMERIC_EPSILON;
    }
    return viewPosition.xyz / w;
}

float ViewDistance(ivec2 pixel, float depth) {
    return length(ReconstructViewPosition(pixel, depth));
}

vec3 ReconstructPlayerPosition(ivec2 pixel, float depth) {
    return (gbufferModelViewInverse * vec4(ReconstructViewPosition(pixel, depth), 1.0)).xyz;
}

float FogAmount(vec3 playerPos) {
    return FogAmountAt(playerPos);
}

float OutlineDistanceFade(float radius) {
    float control = clamp(float(OUTLINE_DISTANCE_FADE), 0.0, 1.0);
    if (control <= 0.0) {
        return 1.0;
    }

    float fadeEnd = max(far, NUMERIC_EPSILON) * 0.98;
    float fadeStart = mix(fadeEnd, max(far, NUMERIC_EPSILON) * 0.45, control);
    return mix(1.0, 1.0 - smoothstep(fadeStart, fadeEnd, radius), control);
}

float OutlineApparentFade(float radius) {
    float control = clamp(float(OUTLINE_APPARENT_FADE), 0.0, 1.0);
    if (control <= 0.0) {
        return 1.0;
    }

    float apparent = clamp(OUTLINE_APPARENT_REFERENCE_DISTANCE
                         / max(radius, NUMERIC_EPSILON), 0.0, 1.0);
    float fade = smoothstep(0.0, 1.0, apparent);
    return mix(1.0, fade, control);
}

float OutlineAtmosphereVisibilityAt(vec3 playerPos) {
#ifdef OUTLINE_ATMOSPHERIC_FOG
#ifdef ATMOSPHERE_FOG
    float storm = StormAmount() * smoothstep(0.15, 0.85, float(eyeBrightnessSmooth.y) / 240.0);
    return (1.0 - FogAmountAt(playerPos)) * (1.0 - 0.7 * storm);
#else
    float lPos = length(playerPos);
    float bound = max(far, NUMERIC_EPSILON);
    float fogStartDistance = bound * 0.70;
    float fogEndDistance = max(bound * 0.98, fogStartDistance + NUMERIC_EPSILON);
    return 1.0 - smoothstep(fogStartDistance, fogEndDistance, lPos);
#endif
#else
    return 1.0;
#endif
}

bool MatchesFoliageMask(vec4 mask, float sampledDepth) {
    float maskDepth = UnpackDepth24(mask.rgb);
    return mask.a > 0.90
        && abs(maskDepth - sampledDepth) <= DEPTH24_TOLERANCE;
}

struct OutlineSample {
    float distance;
    bool foliage;
    bool excluded;
    bool sky;
    bool inside;
};

OutlineSample FetchOutlineSampleCached(ivec2 pixel, OutlineTap tap) {
    OutlineSample s;

    s.inside = tap.inside;
    ivec2 clamped = ClampScreenPixel(pixel);
    vec4 mask = texelFetch(colortex2, clamped, 0);
    float maskDepth = UnpackDepth24(mask.rgb);

    s.excluded = IsOverlayMask(mask) || IsTranslucentMask(mask);

    float depth = tap.depth;
#ifndef OUTLINE_SPRITE_PARTICLES
    if (!s.excluded && IsParticleMask(mask)
        && abs(maskDepth - depth) <= DEPTH24_TOLERANCE) {
        s.excluded = true;
    }
#endif

#ifdef OUTLINE_SPRITE_PARTICLES
    if (!s.excluded && IsParticleMask(mask)) {
        depth = maskDepth;
    }
#endif

    if (!s.excluded && IsOutlinableTranslucentMask(mask)) {
        depth = maskDepth;
    }

    if (!s.excluded && (IsUnoutlinedMask(mask) || IsForeignSurface(mask, depth))) {
        s.excluded = true;
    }

    s.distance = s.excluded ? 0.0 : LinearDepthDistance(depth);
    s.sky = !s.excluded && depth >= SKY_DEPTH;
    s.foliage = false;
#ifdef OUTLINE_IGNORE_FOLIAGE
    s.foliage = !s.sky && !s.excluded && mask.a > 0.90
        && abs(maskDepth - depth) <= DEPTH24_TOLERANCE;
#endif
    return s;
}

float InverseDepth(OutlineSample s, float inverseCenter) {
    if (s.sky) {
        return 0.0;
    }
    if (s.excluded) {
        return inverseCenter;
    }
    return 1.0 / max(s.distance, NUMERIC_EPSILON);
}

float SignedAxisGradient(float centerDistance, OutlineSample a, OutlineSample b) {
    if (!a.inside || !b.inside) {
        return 0.0;
    }

    float inverseCenter = 1.0 / max(centerDistance, NUMERIC_EPSILON);
    return 2.0 - (InverseDepth(a, inverseCenter)
                + InverseDepth(b, inverseCenter)) / inverseCenter;
}

float Bayer2x2(vec2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float Dither2x2(ivec2 pixel) {
    vec2 p = vec2(pixel);
    return Bayer2x2(p * 0.5) * 0.25 + Bayer2x2(p);
}

float SkyGlow(ivec2 pixel, out vec3 glowColor) {
    const int SKY_SAMPLES = 8;
    const vec2 SKY_SPIRAL[8] = vec2[8](vec2(1.0, 0.0), vec2(-0.7373689, 0.6754903), vec2(0.0874257, -0.996171),
                                       vec2(0.6084389, 0.7936008), vec2(-0.9847135, -0.174182),
                                       vec2(0.8437553, -0.5367281), vec2(-0.2596043, 0.9657151),
                                       vec2(-0.460907, -0.8874484));

    float radius = max(float(OUTLINE_SKY_BLEED_RADIUS), 1.0);
    float dither = Dither2x2(pixel);
    vec2 turn = vec2(cos(dither * 6.2831853), sin(dither * 6.2831853));
    float hits = 0.0;
    float nearest = SKY_DISTANCE;
    glowColor = vec3(0.0);

    for (int i = 0; i < SKY_SAMPLES; ++i) {
        float t = (float(i) + dither) / float(SKY_SAMPLES);
        vec2 spiral = SKY_SPIRAL[i];
        vec2 offset = vec2(spiral.x * turn.x - spiral.y * turn.y, spiral.y * turn.x + spiral.x * turn.y) * radius * sqrt(t);
        ivec2 tap = pixel + ivec2(floor(offset + 0.5));
        if (tap != ClampScreenPixel(tap)) {
            continue;
        }

        float depth = ReadOutlineDepth(tap);
        if (depth >= SKY_DEPTH) {
            continue;
        }
        vec4 mask = texelFetch(colortex2, tap, 0);
        if (IsUnoutlinedMask(mask) || IsForeignSurface(mask, depth)) {
            continue;
        }

        hits += 1.0 - sqrt(t) * 0.65;
        float d = LinearDepthDistance(depth);
        if (d < nearest) {
            nearest = d;
            glowColor = texelFetch(colortex0, tap, 0).rgb;
        }
    }
    if (nearest >= SKY_DISTANCE) {
        return 0.0;
    }

    float apparent = clamp(OUTLINE_REFERENCE_DISTANCE / nearest, 0.0, 1.0);
    apparent *= OutlineAtmosphereVisibilityAt(vec3(nearest, 0.0, 0.0));
    return hits / float(SKY_SAMPLES) * apparent;
}

void OutlineNearer(OutlineSample s, ivec2 offset, inout float nearDistance, inout float nextDistance,
                   inout ivec4 nearOffsets) {
    if (s.foliage || s.excluded || s.sky || !s.inside) {
        return;
    }
    if (s.distance < nearDistance) {
        nextDistance = nearDistance;
        nearDistance = s.distance;
        nearOffsets = ivec4(offset, nearOffsets.xy);
    } else if (s.distance < nextDistance) {
        nextDistance = s.distance;
        nearOffsets.zw = offset;
    }
}

float OutlineRingSignal(ivec2 pixel, float centerDistance, int radius,
                OutlineTap tapA0, OutlineTap tapA1,
                OutlineTap tapB0, OutlineTap tapB1,
                out ivec4 nearOffsets, out float nearDistance) {
    ivec2 oA0 = DIAGONAL_A0 * radius;
    ivec2 oA1 = DIAGONAL_A1 * radius;
    ivec2 oB0 = DIAGONAL_B0 * radius;
    ivec2 oB1 = DIAGONAL_B1 * radius;

    OutlineSample sA0 = FetchOutlineSampleCached(pixel + oA0, tapA0);
    OutlineSample sA1 = FetchOutlineSampleCached(pixel + oA1, tapA1);
    OutlineSample sB0 = FetchOutlineSampleCached(pixel + oB0, tapB0);
    OutlineSample sB1 = FetchOutlineSampleCached(pixel + oB1, tapB1);

    nearOffsets = ivec4(0);
    nearDistance = SKY_DISTANCE;
    float nextDistance = SKY_DISTANCE;
    OutlineNearer(sA0, oA0, nearDistance, nextDistance, nearOffsets);
    OutlineNearer(sA1, oA1, nearDistance, nextDistance, nearOffsets);
    OutlineNearer(sB0, oB0, nearDistance, nextDistance, nearOffsets);
    OutlineNearer(sB1, oB1, nearDistance, nextDistance, nearOffsets);
    if (nextDistance > nearDistance * 1.05 + 0.05) {
        nearOffsets.zw = nearOffsets.xy;
    }

    float axisA = SignedAxisGradient(centerDistance, sA0, sA1);
    float axisB = SignedAxisGradient(centerDistance, sB0, sB1);

    return max(axisA, 0.0) + max(axisB, 0.0);
}

vec3 OutlineRingColor(ivec2 pixel, ivec4 nearOffsets) {
    vec3 color = texelFetch(colortex0, ClampScreenPixel(pixel + nearOffsets.xy), 0).rgb;
    if (nearOffsets.zw != nearOffsets.xy) {
        color = 0.5 * (color + texelFetch(colortex0, ClampScreenPixel(pixel + nearOffsets.zw), 0).rgb);
    }
    return color;
}

vec3 OutlineGlow(vec3 tint, float amount) {
    vec3 glow = tint * 0.45;
    return glow * (amount / max(max(glow.r, max(glow.g, glow.b)), 1.0));
}

#if OUTLINE_STYLE == 1
const float OUTLINE_STYLE_SOFTNESS = 0.0625;
const float OUTLINE_STYLE_INTENSITY = 1.5;
const float OUTLINE_STYLE_BRIGHTNESS = 1.48;
#else
const float OUTLINE_STYLE_SOFTNESS = 1.0;
const float OUTLINE_STYLE_INTENSITY = 1.0;
const float OUTLINE_STYLE_BRIGHTNESS = 1.0;
#endif

float OutlineRamp(float rawSignal) {
    float soft = clamp(float(OUTLINE_SOFTNESS) * OUTLINE_STYLE_SOFTNESS, 0.0, 1.0);
    float lo = max(float(OUTLINE_THRESHOLD), 1.0e-4);
    float hi = lo * mix(1.20, 6.50, soft);
    return smoothstep(lo, hi, rawSignal);
}

vec3 DimensionOutlineTint() {
    if (IsNether()) {
        return vec3(1.12, 0.92, 0.72);
    }
    if (IsEnd()) {
        return vec3(0.92, 0.84, 1.15);
    }
    return vec3(1.0);
}

vec3 OutlineTint(vec3 sceneColor, vec3 neighborColor) {
    float luma = dot(neighborColor, LUMINANCE_WEIGHTS);

    vec3 saturated = max(mix(vec3(luma), neighborColor,
                            float(OUTLINE_SATURATION)), vec3(0.0));
    vec3 lifted = saturated * (float(OUTLINE_BRIGHTNESS) * OUTLINE_STYLE_BRIGHTNESS) * DimensionOutlineTint();
    return max(lifted, sceneColor * 0.10);
}

float ScaleOutlineRadius(float radius) {
    float base = float(OUTLINE_THICKNESS);
#ifdef OUTLINE_WORLD_SCALED
    float fovNorm = abs(gbufferProjection[1][1]) / OUTLINE_REFERENCE_PROJECTION_Y;
    float scale = min(1.0, fovNorm * OUTLINE_REFERENCE_DISTANCE
                    / max(radius, NUMERIC_EPSILON));
    base *= scale;
#endif
    return base;
}

int RoundOutlineRadius(float base, float dither, int maxRadius) {
    return clamp(int(base + dither), 1, maxRadius);
}

struct EdgeCenter {
    vec4 mask;
    float topDepth;
    float opaqueDepth;
    bool measured;
    float depth;
    float distance;
    float radius;
    float scaledRadius;
    bool faded;
    float distanceFade;
    float apparentFade;
    float atmosphere;
};

EdgeCenter ReadEdgeCenter(ivec2 pixel) {
    EdgeCenter c;
    ivec2 tap = ClampScreenPixel(pixel);
    c.mask = texelFetch(colortex2, tap, 0);
    c.topDepth = texelFetch(depthtex0, tap, 0).r;
    c.opaqueDepth = texelFetch(depthtex1, tap, 0).r;
    c.measured = false;
    c.faded = false;
    return c;
}

void MeasureEdgeCenter(inout EdgeCenter c, ivec2 pixel, float depth) {
    if (c.measured && c.depth == depth) {
        return;
    }
    c.measured = true;
    c.faded = false;
    c.depth = depth;
    c.distance = LinearDepthDistance(depth);
    c.radius = ViewDistance(pixel, depth);
    c.scaledRadius = ScaleOutlineRadius(c.radius);
}

void FadeEdgeCenter(inout EdgeCenter c, ivec2 pixel) {
    if (c.faded) {
        return;
    }
    c.faded = true;
    c.distanceFade = OutlineDistanceFade(c.radius);
    c.apparentFade = OutlineApparentFade(c.radius);
    c.atmosphere = OutlineAtmosphereVisibilityAt(ReconstructPlayerPosition(pixel, c.depth));
}

vec3 ApplyOutline(vec3 sceneColor, ivec2 pixel, inout EdgeCenter c) {
#ifndef OUTLINE_ENABLED
    return sceneColor;
#else
    vec4 centerMask = c.mask;
    if (IsTranslucentMask(centerMask) || IsOverlayMask(centerMask) || IsUnoutlinedMask(centerMask)) {
        return sceneColor;
    }

    ivec2 centerTap = ClampScreenPixel(pixel);
#ifdef OUTLINE_PARTICLES
    float centerDepth = WithLodDepth(centerTap, c.topDepth);
#else
    float centerDepth = WithLodDepth(centerTap, c.opaqueDepth);
#endif
#ifdef OUTLINE_SPRITE_PARTICLES
    if (IsParticleMask(centerMask)) {
        centerDepth = UnpackDepth24(centerMask.rgb);
    }
#endif
    if (IsOutlinableTranslucentMask(centerMask)) {
        centerDepth = UnpackDepth24(centerMask.rgb);
    }
    if (centerDepth >= SKY_DEPTH) {
#ifdef OUTLINE_SKY_BLEED
        if (IsNether()) {
            return sceneColor;
        }
        vec3 glowColor;
        float glow = SkyGlow(pixel, glowColor);
        if (glow <= 0.0) {
            return sceneColor;
        }
        float amount = pow(glow, 1.4) * float(OUTLINE_HALO_STRENGTH)
                     * clamp(float(OUTLINE_INTENSITY), 0.0, 1.5);
        return sceneColor + OutlineGlow(OutlineTint(sceneColor, glowColor), amount);
#else
        return sceneColor;
#endif
    }

#ifndef OUTLINE_SPRITE_PARTICLES
    if (IsParticleMask(centerMask)
        && abs(UnpackDepth24(centerMask.rgb) - centerDepth) <= DEPTH24_TOLERANCE) {
        return sceneColor;
    }
#endif

#ifdef OUTLINE_IGNORE_FOLIAGE
    if (MatchesFoliageMask(centerMask, centerDepth)) {
        return sceneColor;
    }
#endif
    if (IsForeignSurface(centerMask, centerDepth)) {
        return sceneColor;
    }

    MeasureEdgeCenter(c, pixel, centerDepth);
    float centerDistance = c.distance;
    float radius = c.radius;
    float scaledRadius = c.scaledRadius;
    float dither = Dither2x2(pixel);

    int coreRadius = RoundOutlineRadius(scaledRadius, dither, 4);
    int haloRadius = 0;
#ifdef OUTLINE_HALO
    float haloScale = IsEnd() ? 1.5 : 1.0;
    haloRadius = max(
        RoundOutlineRadius(scaledRadius * float(OUTLINE_HALO_RADIUS) * haloScale, dither, 10),
        coreRadius + 1
    );
#endif

    float gateTolerance = max(float(OUTLINE_THRESHOLD), 1.0e-4) * 0.45;
    float flatCenter = OutlineFlatDepth(centerDepth);

    OutlineTap coreTapA0 = FetchOutlineTap(pixel + DIAGONAL_A0 * coreRadius);
    OutlineTap coreTapA1 = FetchOutlineTap(pixel + DIAGONAL_A1 * coreRadius);
    OutlineTap coreTapB0 = FetchOutlineTap(pixel + DIAGONAL_B0 * coreRadius);
    OutlineTap coreTapB1 = FetchOutlineTap(pixel + DIAGONAL_B1 * coreRadius);
#ifdef OUTLINE_HALO
    OutlineTap haloTapA0 = FetchOutlineTap(pixel + DIAGONAL_A0 * haloRadius);
    OutlineTap haloTapA1 = FetchOutlineTap(pixel + DIAGONAL_A1 * haloRadius);
    OutlineTap haloTapB0 = FetchOutlineTap(pixel + DIAGONAL_B0 * haloRadius);
    OutlineTap haloTapB1 = FetchOutlineTap(pixel + DIAGONAL_B1 * haloRadius);

    bool neighborhoodFlat =
        OutlineAxisIsPlanar(coreTapA0, coreTapA1, flatCenter, gateTolerance)
        && OutlineAxisIsPlanar(coreTapB0, coreTapB1, flatCenter, gateTolerance)
        && OutlineAxisIsPlanar(haloTapA0, haloTapA1, flatCenter, gateTolerance)
        && OutlineAxisIsPlanar(haloTapB0, haloTapB1, flatCenter, gateTolerance);
#else
    bool neighborhoodFlat =
        OutlineAxisIsPlanar(coreTapA0, coreTapA1, flatCenter, gateTolerance)
        && OutlineAxisIsPlanar(coreTapB0, coreTapB1, flatCenter, gateTolerance);
#endif
    if (neighborhoodFlat) {
        return sceneColor;
    }

    ivec4 coreOffsets;
    float coreNear;
    float coreSignal = OutlineRingSignal(pixel, centerDistance, coreRadius,
                                coreTapA0, coreTapA1, coreTapB0, coreTapB1,
                                coreOffsets, coreNear);

    float core = OutlineRamp(coreSignal);

    float halo = 0.0;
#ifdef OUTLINE_HALO
    ivec4 outerOffsets;
    float outerNear;
    float haloSignal = OutlineRingSignal(pixel, centerDistance, haloRadius,
                                haloTapA0, haloTapA1, haloTapB0, haloTapB1,
                                outerOffsets, outerNear);

    float haloApparent = clamp(OUTLINE_REFERENCE_DISTANCE
                             / max(radius, NUMERIC_EPSILON), 0.0, 1.0);
    halo = pow(OutlineRamp(haloSignal), 0.55) * float(OUTLINE_HALO_STRENGTH)
         * haloApparent;
#endif

    FadeEdgeCenter(c, pixel);
    float exposure = clamp(float(OUTLINE_INTENSITY) * OUTLINE_STYLE_INTENSITY, 0.0, 1.5)
                   * c.distanceFade * c.apparentFade * c.atmosphere;

    bool reducedContour = IsTransparentCenter(centerMask);
    float reducedCore = reducedContour ? float(OUTLINE_PARTICLE_CORE_STRENGTH) : 1.0;
    float reducedHalo = reducedContour ? float(OUTLINE_PARTICLE_HALO_STRENGTH) : 1.0;

    float coreAmount = core * exposure * reducedCore;
    float haloAmount = halo * (1.0 - core) * exposure * reducedHalo;

    if (coreAmount + haloAmount <= 0.0) {
        return sceneColor;
    }

    vec3 coreColor = coreNear < SKY_DISTANCE ? OutlineRingColor(pixel, coreOffsets) : vec3(0.0);
    vec3 haloColor = coreColor;
#ifdef OUTLINE_HALO
    if (outerNear < coreNear) {
        haloColor = OutlineRingColor(pixel, outerOffsets);
    }
#endif
    vec3 coreTint = OutlineTint(sceneColor, coreNear < SKY_DISTANCE
                                         ? coreColor : sceneColor);
    vec3 haloTint = OutlineTint(sceneColor, haloColor);

    return sceneColor + OutlineGlow(coreTint, coreAmount) + OutlineGlow(haloTint, haloAmount);
#endif
}
