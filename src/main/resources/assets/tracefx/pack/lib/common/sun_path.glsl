#ifndef SUN_PATH_GLSL
#define SUN_PATH_GLSL

#include "/lib/settings.glsl"

uniform float sunAngle;
uniform vec3 sunPathIrisDir;
#if SUN_SEASONS > 0
uniform vec3 sunPathDirection;
#endif

const float SUN_PATH_TILT = sunPathRotation * 0.017453293;

vec3 SunPathIris() {
    return sunPathIrisDir;
}

vec3 SunPathSun() {
#if SUN_SEASONS > 0
    return sunPathDirection;
#else
    return SunPathIris();
#endif
}

vec3 SunPathLight() {
    return sunAngle <= 0.5 ? SunPathSun() : -SunPathSun();
}

vec3 SunPathTurn(vec3 v, vec3 from, vec3 to) {
    vec3 axis = cross(from, to);
    float c = dot(from, to);
    return v * c + cross(axis, v) + axis * (dot(axis, v) / (1.0 + c));
}

vec3 SunPathFromIris(vec3 irisDir) {
#if SUN_SEASONS > 0
    return SunPathTurn(irisDir, SunPathIris(), SunPathSun());
#else
    return irisDir;
#endif
}

vec3 SunPathToIris(vec3 dir) {
#if SUN_SEASONS > 0
    return SunPathTurn(dir, SunPathSun(), SunPathIris());
#else
    return dir;
#endif
}

vec3 SunPathUntilt(vec3 dir) {
    return vec3(dir.x, dir.y * cos(SUN_PATH_TILT) - dir.z * sin(SUN_PATH_TILT),
                dir.y * sin(SUN_PATH_TILT) + dir.z * cos(SUN_PATH_TILT));
}

#endif
