#ifndef HAZE_LIGHT_GLSL
#define HAZE_LIGHT_GLSL

#include "/lib/atmosphere/air_layer.glsl"

const float HAZE_SKY_REACH = 160.0;

vec3 HazeLight(vec3 dir, float forward) {
    vec3 lightDir = SunPathLight();
    vec3 sun = sunAngle <= 0.5
             ? mix(vec3(1.00, 0.52, 0.28), vec3(1.00, 0.93, 0.85), smoothstep(0.02, 0.35, lightDir.y))
             : vec3(0.30, 0.40, 0.65) * 0.35;
    sun *= smoothstep(-0.02, 0.10, lightDir.y) * (1.0 - 0.8 * rainStrength);
    float phase = mix(1.0, AirPhase(dot(dir, lightDir), forward), 0.7) * 0.26;
    return sun * phase + VisibleSkyColor(normalize(vec3(dir.x, 0.15, dir.z))) * 0.95;
}

#endif
