#ifndef WATER_CONSTANTS_GLSL
#define WATER_CONSTANTS_GLSL

const vec2 waterFlow = vec2(0.06, -0.04);
const float waterWaveStrength = 0.60;
const float waterNormalScale = 0.04;
const float waterNormalSpeed = 0.05;
const float waterNormalStrength = 2.00;
const float waterRampMidpoint = 0.31;
const float waterShine = 1.00;
const float waterPatternFadeDistance = 275.0;
const float waterPatternFadeStrength = 1.30;
const vec3 waterDayDeepColor = vec3(0.03, 0.10, 0.18);
const vec3 waterDayCrestColor = vec3(0.55, 0.72, 0.78);
const vec3 waterNightColor = vec3(0.35, 1.00, 1.00);

#endif
