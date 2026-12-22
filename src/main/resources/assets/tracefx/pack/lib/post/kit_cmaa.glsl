#ifndef KIT_CMAA_GLSL
#define KIT_CMAA_GLSL

// CMAA2 2.3 (Conservative Morphological Anti-Aliasing) by Filip Strugar, Copyright (c) 2018 Intel
// Corporation, ported from https://github.com/GameTechDev/CMAA2 under the Apache 2.0 license, see
// THIRD-PARTY-LICENSES.txt. Changed for Trace: three fragment passes gather what the original scatters.

#include "/lib/post/kit_settings.glsl"

uniform sampler2D colortex2;
#ifndef VIEW_SIZE_UNIFORMS
#define VIEW_SIZE_UNIFORMS
uniform float viewWidth;
uniform float viewHeight;
#endif

const float CMAA_LOCAL_CONTRAST = 0.10;
const float CMAA_SHAPE_BLUR = 0.10;
const float CMAA_MAX_LINE = 86.0;
const float CMAA_SYMMETRY_OFFSET = 0.22;
const float CMAA_DAMPENING = 0.15;
const float CMAA_SHAPE_WEIGHT = 0.8;
const float CMAA_LINE_WEIGHT = 1.8;
const int CMAA_LINE_REACH = 43;

const int CMAA_RIGHT = 1;
const int CMAA_BOTTOM = 2;
const int CMAA_LEFT = 4;
const int CMAA_TOP = 8;
const int CMAA_EDGE_BITS = 15;
const int CMAA_Z = 16;
const int CMAA_HORIZONTAL = 32;
const int CMAA_INVERTED = 64;
const int CMAA_Z_TYPE = 112;

ivec2 CmaaTap(ivec2 pixel, ivec2 offset) {
    return pixel + ivec2(offset.x, -offset.y);
}

ivec2 cmaaScreen = ivec2(0);

ivec4 CmaaRead(ivec2 pixel) {
    if (any(lessThan(pixel, ivec2(0))) || any(greaterThanEqual(pixel, cmaaScreen))) {
        return ivec4(0);
    }
    return ivec4(round(texelFetch(colortex2, pixel, 0) * 255.0));
}

vec4 CmaaEdgeVector(int bits) {
    return vec4(notEqual(ivec4(bits) & ivec4(CMAA_RIGHT, CMAA_BOTTOM, CMAA_LEFT, CMAA_TOP), ivec4(0)));
}

bool CmaaCorner(vec4 edges) {
    return edges.x * edges.y + edges.y * edges.z + edges.z * edges.w + edges.w * edges.x != 0.0;
}

int CmaaEdgeBits(float luma[9]) {
    float rightOfAboveLeft = abs(luma[0] - luma[1]);
    float rightOfAbove = abs(luma[1] - luma[2]);
    float rightOfLeft = abs(luma[3] - luma[4]);
    float rightOfCenter = abs(luma[4] - luma[5]);
    float rightOfBelowLeft = abs(luma[6] - luma[7]);
    float rightOfBelow = abs(luma[7] - luma[8]);
    float belowOfAboveLeft = abs(luma[0] - luma[3]);
    float belowOfAbove = abs(luma[1] - luma[4]);
    float belowOfAboveRight = abs(luma[2] - luma[5]);
    float belowOfLeft = abs(luma[3] - luma[6]);
    float belowOfCenter = abs(luma[4] - luma[7]);
    float belowOfRight = abs(luma[5] - luma[8]);

    int bits = 0;
    if (rightOfCenter - max(max(belowOfAbove, belowOfCenter), max(belowOfAboveRight, belowOfRight)) * CMAA_LOCAL_CONTRAST > CMAA_THRESHOLD) {
        bits |= CMAA_RIGHT;
    }
    if (belowOfCenter - max(max(rightOfLeft, rightOfCenter), max(rightOfBelowLeft, rightOfBelow)) * CMAA_LOCAL_CONTRAST > CMAA_THRESHOLD) {
        bits |= CMAA_BOTTOM;
    }
    if (rightOfLeft - max(max(belowOfAboveLeft, belowOfLeft), max(belowOfAbove, belowOfCenter)) * CMAA_LOCAL_CONTRAST > CMAA_THRESHOLD) {
        bits |= CMAA_LEFT;
    }
    if (belowOfAbove - max(max(rightOfAboveLeft, rightOfAbove), max(rightOfLeft, rightOfCenter)) * CMAA_LOCAL_CONTRAST > CMAA_THRESHOLD) {
        bits |= CMAA_TOP;
    }
    return bits;
}

vec4 CmaaSimpleShape(vec4 edges, vec4 edgesLeft, vec4 edgesRight, vec4 edgesTop, vec4 edgesBottom) {
    float fromRight = edges.r;
    float fromBelow = edges.g;
    float fromLeft = edges.b;
    float fromAbove = edges.a;
    float blurCoeff = CMAA_SHAPE_BLUR;
    float numberOfEdges = dot(edges, vec4(1.0));
    float numberOfEdgesAllAround = dot(edgesLeft.bga + edgesRight.rga + edgesTop.rba + edgesBottom.rgb, vec3(1.0));
    if (numberOfEdges == 2.0) {
        blurCoeff *= 0.75;
        fromRight += 0.9 * (edges.g * edgesTop.r * (1.0 - edgesLeft.g) + edges.a * edgesBottom.r * (1.0 - edgesLeft.a));
        fromBelow += 0.9 * (edges.b * edgesRight.g * (1.0 - edgesTop.b) + edges.r * edgesLeft.g * (1.0 - edgesTop.r));
        fromLeft += 0.9 * (edges.a * edgesBottom.b * (1.0 - edgesRight.a) + edges.g * edgesTop.b * (1.0 - edgesRight.g));
        fromAbove += 0.9 * (edges.r * edgesLeft.a * (1.0 - edgesBottom.r) + edges.b * edgesRight.a * (1.0 - edgesBottom.b));
    }
    blurCoeff *= clamp(1.30 - numberOfEdgesAllAround / 10.0, 0.0, 1.0);
    return vec4(fromLeft, fromAbove, fromRight, fromBelow) * blurCoeff;
}

void CmaaDetectZs(vec4 edges, vec4 edgesM1P0, vec4 edgesP1P0, vec4 edgesP2P0, out float invertedZScore, out float normalZScore) {
    invertedZScore = edges.r * edges.g * edgesP1P0.a;
    invertedZScore *= 2.0 + (edgesM1P0.g + edgesP2P0.a) - (edges.a + edgesP1P0.g)
                    - 0.7 * (edgesP2P0.g + edgesM1P0.a + edges.b + edgesP1P0.r);
    normalZScore = edges.r * edges.a * edgesP1P0.g;
    normalZScore *= 2.0 + (edgesM1P0.a + edgesP2P0.g) - (edges.g + edgesP1P0.a)
                  - 0.7 * (edgesP2P0.a + edgesM1P0.g + edges.b + edgesP1P0.r);
}

vec2 CmaaLineLengths(ivec2 pixel, bool horizontal, bool invertedZ) {
    int traceLeft = horizontal ? CMAA_TOP : CMAA_LEFT;
    int traceRight = horizontal ? CMAA_BOTTOM : CMAA_RIGHT;
    if (invertedZ) {
        int swapped = traceLeft;
        traceLeft = traceRight;
        traceRight = swapped;
    }
    ivec2 stepRight = horizontal ? ivec2(1, 0) : ivec2(0, -1);
    bool continueLeft = true;
    bool continueRight = true;
    float lineLengthLeft = 1.0;
    float lineLengthRight = 1.0;
    for (int i = 0; i < 48; i++) {
        int left = int(lineLengthLeft);
        int right = int(lineLengthRight) + 1;
        int edgeLeft = CmaaRead(CmaaTap(pixel, -stepRight * left)).r;
        int edgeRight = CmaaRead(CmaaTap(pixel, stepRight * right)).r;
        int nextLeft = CmaaRead(CmaaTap(pixel, -stepRight * (left + 1))).r;
        int nextRight = CmaaRead(CmaaTap(pixel, stepRight * (right + 1))).r;
        for (int k = 0; k < 2; k++) {
            continueLeft = continueLeft && (edgeLeft & traceLeft) != 0;
            continueRight = continueRight && (edgeRight & traceRight) != 0;
            lineLengthLeft += float(continueLeft);
            lineLengthRight += float(continueRight);
            float maxLR = max(lineLengthRight, lineLengthLeft);
            if (!continueLeft && !continueRight) {
                maxLR = CMAA_MAX_LINE;
            }
            if (maxLR >= min(CMAA_MAX_LINE, 1.25 * min(lineLengthRight, lineLengthLeft) - 0.25)) {
                return vec2(lineLengthLeft, lineLengthRight);
            }
            edgeLeft = nextLeft;
            edgeRight = nextRight;
        }
    }
    return vec2(lineLengthLeft, lineLengthRight);
}

vec4 CmaaShape(ivec2 pixel) {
    cmaaScreen = ivec2(viewWidth, viewHeight);
    int bits = CmaaRead(pixel).r & CMAA_EDGE_BITS;
    vec4 none = vec4(float(bits) / 255.0, 0.0, 0.0, 0.0);
    vec4 edges = CmaaEdgeVector(bits);
    if (!CmaaCorner(edges)) {
        return none;
    }
    vec4 edgesLeft = CmaaEdgeVector(CmaaRead(CmaaTap(pixel, ivec2(-1, 0))).r);
    vec4 edgesRight = CmaaEdgeVector(CmaaRead(CmaaTap(pixel, ivec2(1, 0))).r);
    vec4 edgesTop = CmaaEdgeVector(CmaaRead(CmaaTap(pixel, ivec2(0, -1))).r);
    vec4 edgesBottom = CmaaEdgeVector(CmaaRead(CmaaTap(pixel, ivec2(0, 1))).r);

    float invertedZScore;
    float normalZScore;
    vec4 edgesP2P0 = CmaaEdgeVector(CmaaRead(CmaaTap(pixel, ivec2(2, 0))).r);
    CmaaDetectZs(edges, edgesLeft, edgesRight, edgesP2P0, invertedZScore, normalZScore);
    float maxScore = max(invertedZScore, normalZScore);
    bool horizontal = true;
    bool invertedZ = false;
    if (maxScore > 0.0) {
        invertedZ = invertedZScore > normalZScore;
    }

    edgesP2P0 = CmaaEdgeVector(CmaaRead(CmaaTap(pixel, ivec2(0, -2))).r);
    CmaaDetectZs(edges.argb, edgesBottom.argb, edgesTop.argb, edgesP2P0.argb, invertedZScore, normalZScore);
    float vertScore = max(invertedZScore, normalZScore);
    if (vertScore > maxScore) {
        maxScore = vertScore;
        horizontal = false;
        invertedZ = invertedZScore > normalZScore;
    }
    if (maxScore <= 0.0) {
        return none;
    }

    float shapeQualityScore = floor(clamp(4.0 - maxScore, 0.0, 3.0));
    vec2 lineLengths = CmaaLineLengths(pixel, horizontal, invertedZ) - shapeQualityScore;
    if (lineLengths.x + lineLengths.y < 5.0) {
        return none;
    }
    int zType = CMAA_Z | (horizontal ? CMAA_HORIZONTAL : 0) | (invertedZ ? CMAA_INVERTED : 0);
    return vec4(float(bits | zType), lineLengths.x, lineLengths.y, shapeQualityScore) / 255.0;
}

float CmaaLineBlend(float index, ivec4 shape) {
    float lineLengthLeft = float(shape.g);
    float lineLengthRight = float(shape.b);
    float loopFrom = 1.0 - floor((lineLengthLeft + 1.0) / 2.0);
    float loopTo = floor((lineLengthRight + 1.0) / 2.0);
    if (index < loopFrom || index > loopTo) {
        return -1.0;
    }
    float leftOdd = CMAA_SYMMETRY_OFFSET * mod(lineLengthLeft, 2.0);
    float rightOdd = CMAA_SYMMETRY_OFFSET * mod(lineLengthRight, 2.0);
    float dampenEffect = clamp((lineLengthLeft + lineLengthRight - float(shape.a)) * CMAA_DAMPENING, 0.0, 1.0);
    float lerpStep = 1.0 / (loopTo - loopFrom + 1.0 - leftOdd - rightOdd);
    float lerpFromK = (0.5 - leftOdd - loopFrom) * lerpStep;
    float secondPart = index > 0.0 ? 1.0 : 0.0;
    float lerpK = ((lerpStep * index + lerpFromK) * (1.0 - secondPart * 2.0) + secondPart) * dampenEffect;
    return floor(clamp(lerpK, 0.0, 1.0) * 1023.0 + 0.5) / 1023.0;
}

void CmaaAddLine(float index, ivec4 shape, int zType, inout float weight, inout float total) {
    if ((shape.r & CMAA_Z_TYPE) != zType) {
        return;
    }
    float lerpK = CmaaLineBlend(index, shape);
    if (lerpK >= 0.0) {
        weight += CMAA_LINE_WEIGHT * lerpK;
        total += CMAA_LINE_WEIGHT;
    }
}

void CmaaLines(ivec2 pixel, ivec2 stepRight, int edgeA, int edgeB, int armA, ivec4 own, ivec4 behind,
               inout float weightA, inout float weightB, inout float total) {
    int armB = armA ^ CMAA_INVERTED;
    bool aliveA = (own.r & edgeA) != 0;
    bool aliveB = (own.r & edgeB) != 0;
    if (aliveA) {
        CmaaAddLine(0.0, own, armA, weightA, total);
        CmaaAddLine(1.0, behind, armB, weightA, total);
        aliveA = (behind.r & edgeA) != 0;
    }
    if (aliveB) {
        CmaaAddLine(0.0, own, armB, weightB, total);
        CmaaAddLine(1.0, behind, armA, weightB, total);
        aliveB = (behind.r & edgeB) != 0;
    }
    for (int d = 1; d < CMAA_LINE_REACH && (aliveA || aliveB); d++) {
        ivec4 ahead = CmaaRead(CmaaTap(pixel, stepRight * d));
        ivec4 back = CmaaRead(CmaaTap(pixel, -stepRight * (d + 1)));
        aliveA = aliveA && (ahead.r & edgeA) != 0;
        aliveB = aliveB && (ahead.r & edgeB) != 0;
        if (aliveA) {
            CmaaAddLine(-float(d), ahead, armA, weightA, total);
            CmaaAddLine(float(d + 1), back, armB, weightA, total);
            aliveA = (back.r & edgeA) != 0;
        }
        if (aliveB) {
            CmaaAddLine(-float(d), ahead, armB, weightB, total);
            CmaaAddLine(float(d + 1), back, armA, weightB, total);
            aliveB = (back.r & edgeB) != 0;
        }
    }
}

vec4 CmaaBlendWeights(ivec2 pixel, out bool edgePixel) {
    cmaaScreen = ivec2(viewWidth, viewHeight);
    ivec4 own = CmaaRead(pixel);
    int bits = own.r & CMAA_EDGE_BITS;
    edgePixel = bits != 0;
    if (bits == 0) {
        return vec4(0.0);
    }
    ivec4 left = CmaaRead(CmaaTap(pixel, ivec2(-1, 0)));
    ivec4 above = CmaaRead(CmaaTap(pixel, ivec2(0, -1)));
    ivec4 right = CmaaRead(CmaaTap(pixel, ivec2(1, 0)));
    ivec4 below = CmaaRead(CmaaTap(pixel, ivec2(0, 1)));
    vec4 edges = CmaaEdgeVector(bits);
    vec4 weights = vec4(0.0);
    float total = 0.0;
    if (CmaaCorner(edges)) {
        weights = CMAA_SHAPE_WEIGHT * CmaaSimpleShape(edges, CmaaEdgeVector(left.r), CmaaEdgeVector(right.r),
                                                      CmaaEdgeVector(above.r), CmaaEdgeVector(below.r));
        total = CMAA_SHAPE_WEIGHT;
    }
    float weightLeft = 0.0;
    float weightRight = 0.0;
    float weightAbove = 0.0;
    float weightBelow = 0.0;
    CmaaLines(pixel, ivec2(0, -1), CMAA_LEFT, CMAA_RIGHT, CMAA_Z, own, below, weightLeft, weightRight, total);
    CmaaLines(pixel, ivec2(1, 0), CMAA_TOP, CMAA_BOTTOM, CMAA_Z | CMAA_HORIZONTAL, own, left, weightAbove, weightBelow,
              total);
    weights += vec4(weightLeft, weightAbove, weightRight, weightBelow);
    return total > 0.0 ? weights / total : vec4(0.0);
}

#endif
