#ifndef AIR_GLSL
#define AIR_GLSL

#include "/lib/atmosphere/air_layer.glsl"
#include "/lib/atmosphere/sandstorm.glsl"
#ifdef SHAFTS_IN_AIR
#include "/lib/atmosphere/world_shafts.glsl"
#endif
#ifdef WEATHER_SANDSTORM
uniform float stormFloor;
#endif
#if defined FLOOD_ACTIVE && defined RC_HANDHELD_LIGHT
#include "/lib/rc/rc_held_light.glsl"
#endif

const float AIR_CLEAN_DENSITY = 0.35;
const int AIR_STEPS = 14;
const float AIR_MARCH_DISTANCE = 160.0;


float AirLatticeHash(ivec3 cell) {
    uvec3 u = uvec3(cell & 1023);
    uint h = (u.x * 73856093u) ^ (u.y * 19349663u) ^ (u.z * 83492791u);
    h ^= h >> 13u;
    h *= 0x5bd1e995u;
    h ^= h >> 15u;
    return float(h & 0xFFFFu) / 65535.0;
}

float AirValueNoise(vec3 p) {
    vec3 i = floor(p);
    vec3 f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    ivec3 c = ivec3(i);
    float x00 = mix(AirLatticeHash(c), AirLatticeHash(c + ivec3(1, 0, 0)), f.x);
    float x10 = mix(AirLatticeHash(c + ivec3(0, 1, 0)), AirLatticeHash(c + ivec3(1, 1, 0)), f.x);
    float x01 = mix(AirLatticeHash(c + ivec3(0, 0, 1)), AirLatticeHash(c + ivec3(1, 0, 1)), f.x);
    float x11 = mix(AirLatticeHash(c + ivec3(0, 1, 1)), AirLatticeHash(c + ivec3(1, 1, 1)), f.x);
    return mix(mix(x00, x10, f.y), mix(x01, x11, f.y), f.z);
}

float AirSkyAccess() {
    if (!IsOverworldSky()) {
        return 1.0;
    }
    return smoothstep(0.15, 0.85, float(eyeBrightnessSmooth.y) / 240.0);
}

vec2 AirOpticalDepth(vec3 a, vec3 b, vec3 p, float skyAccess) {
    float span = distance(a, b);
    if (IsNether()) {
        return AIR_BASE_DENSITY * float(ATMOSPHERE_DENSITY) * vec2(1.2 * span, 0.0);
    }
    float y0 = a.y + cameraPosition.y;
    float y1 = b.y + cameraPosition.y;
    vec3 worldPos = p + cameraPosition;
    float weather = 1.0 + 2.5 * rainStrength + 1.5 * thunderStrength;
    float cold = clamp(airClimateCold, 0.0, 1.0);
    float warm = clamp(airClimateWarm, 0.0, 1.0);
    float humid = clamp(airClimateHumid, 0.0, 1.0);
    float jungle = clamp(airBiomeJungle, 0.0, 1.0);
    float swamp = clamp(airBiomeSwamp, 0.0, 1.0);
    float river = clamp(airBiomeRiver, 0.0, 1.0);

    float clean = 1.0 - max(BiomeHaze(), rainStrength);
    float depth = (0.12 * span + 0.18 * AirLayerDepth(y0, y1, span, 62.0, 48.0))
                * weather * mix(1.0, 1.5, humid) * mix(1.0, AIR_CLEAN_DENSITY, clean);

    vec3 drift = vec3(0.55, 0.0, 0.30) * frameTimeCounter;
    if (cold + jungle + swamp > 0.0) {
        float swell = 0.75 + 0.5 * AirValueNoise((worldPos + drift * 0.4) / vec3(90.0, 40.0, 90.0));
        if (cold > 0.0) {
            depth += 0.78 * cold * (1.0 + rainStrength) * swell * AirLayerDepth(y0, y1, span, 82.0, 14.0);
        }
        if (jungle > 0.0) {
            depth += 2.4 * jungle * swell * AirLayerDepth(y0, y1, span, 72.0, 14.0);
        }
        if (swamp > 0.0) {
            depth += 2.4 * swamp * swell * AirLayerDepth(y0, y1, span, 64.0, 6.0);
        }
    }
    if (river > 0.0) {
        float wisp = 0.5 + AirValueNoise((worldPos + drift) / vec3(9.0, 3.0, 9.0));
        depth += 5.0 * river * wisp * AirLayerDepth(y0, y1, span, 62.8, 1.4);
    }
#ifdef ATMOSPHERE_CAVE_DUST
    depth += 1.5 * (1.0 - skyAccess) * span;
#endif

    float dust = 0.0;
#ifdef WEATHER_SANDSTORM
    float storm = StormAmount() * skyAccess;
    if (storm > 0.0) {
        vec2 flow = worldPos.xz - WIND_DIRECTION * (7.0 * frameTimeCounter);
        float gust = 0.55 + 0.9 * AirValueNoise(vec3(flow.x / 22.0, frameTimeCounter * 0.07, flow.y / 22.0));
        gust = mix(gust, 1.0, smoothstep(12.0, 48.0, length(p)));
        dust = STORM_HAZE_DENSITY * storm * gust * AirLayerDepth(y0, y1, span, stormFloor, 18.0);
    }
#endif
    return AIR_BASE_DENSITY * float(ATMOSPHERE_DENSITY) * vec2(depth, dust);
}

struct AirRay {
    vec3 lightColor;
    float phase;
    vec3 ambient;
    float skyAccess;
    float stormPhase;
#ifdef SHADOWS
    vec3 shadowStart;
    vec3 shadowStep;
#endif
#ifdef SHAFTS_IN_AIR
    vec3 shaftColor;
#endif
#ifdef SHAFTS_FROXELS
    float shaftReach;
    float shadowDither;
#endif
};


AirRay AirRaySetup(vec3 origin, vec3 dir) {
    AirRay ray;
    ray.skyAccess = AirSkyAccess();
#ifdef SHADOWS
    ray.shadowStart = ShadowClip(origin);
    ray.shadowStep = (ShadowClip(origin + dir * shadowDistance) - ray.shadowStart) / shadowDistance;
#endif
#ifdef SHAFTS_IN_AIR
    ray.shaftColor = ShaftColor(dir);
#endif
#ifdef SHAFTS_FROXELS
    ray.shaftReach = 0.0;
    ray.shadowDither = 0.5;
#endif

    vec3 lightDir = SunPathLight();
    float lightHeight = lightDir.y;
    bool isSun = sunAngle <= 0.5;
    ray.lightColor = isSun
        ? mix(vec3(1.00, 0.52, 0.28), vec3(1.00, 0.93, 0.85), smoothstep(0.02, 0.35, lightHeight))
        : vec3(0.30, 0.40, 0.65) * 0.35;
    ray.lightColor *= smoothstep(-0.02, 0.10, lightHeight) * (1.0 - 0.8 * rainStrength);
    ray.phase = mix(1.0, AirPhase(dot(dir, lightDir), 0.40), 0.6) * 0.26;
    ray.stormPhase = mix(1.0, AirPhase(dot(dir, lightDir), 0.60), 0.7) * 0.26;
#ifdef AMBIENT_AIR_BIOME_TINT
    vec3 tint = AirBiomeTint();
    ray.ambient = SkyColor(normalize(vec3(dir.x, 0.15, dir.z))) * tint * 0.95;
    ray.lightColor *= mix(vec3(1.0), tint, 0.5);
#else
    ray.ambient = VisibleSkyColor(normalize(vec3(dir.x, 0.15, dir.z))) * 0.95;
#endif
    ray.ambient = mix(ray.ambient, vec3(dot(ray.ambient, vec3(0.2126, 0.7152, 0.0722))), 0.5 * rainStrength);
    ray.ambient *= ray.skyAccess;
    if (IsNether()) {
        ray.lightColor = vec3(0.0);
        ray.ambient = fogColor * 1.8;
    }
    return ray;
}

vec4 AirSegment(AirRay ray, vec3 origin, vec3 dir, float t0, float t1, float dither, out float visibility) {
    float t = mix(t0, t1, dither);
    vec3 playerPos = origin + dir * t;
    vec3 worldPos = playerPos + cameraPosition;
    vec2 depths = AirOpticalDepth(origin + dir * t0, origin + dir * t1, playerPos, ray.skyAccess);

    visibility = 1.0;
#ifdef SHADOWS
    if (IsOverworldSky() && ray.skyAccess > 0.0 && t < shadowDistance * 0.95) {
#ifdef SHAFTS_FROXELS
        float shadowT = t0 < ray.shaftReach ? mix(t0, min(t1, ray.shaftReach), ray.shadowDither) : t;
#else
        float shadowT = t;
#endif
        visibility = ShadowAirVisibility(ray.shadowStart + ray.shadowStep * shadowT);
    }
#endif
    float sunReach = ray.skyAccess;
#ifdef SHADOWS
    sunReach *= mix(visibility, 1.0, smoothstep(shadowDistance * 0.80, shadowDistance * 0.95, t));
#endif
    vec3 incoming = ray.lightColor * ray.phase * sunReach + ray.ambient;
#ifdef WEATHER_SANDSTORM
    if (depths.y > 0.0) {
        vec3 sand = StormOchre() * (ray.lightColor * ray.stormPhase * sunReach + ray.ambient);
        incoming = (incoming * depths.x + sand * depths.y) / (depths.x + depths.y);
    }
#endif
#ifdef FLOOD_ACTIVE
    ivec3 offset = abs(ivec3(floor(worldPos)) - ivec3(floor(cameraPosition)));
    float floodReach = min(shadowDistance * VOXEL_REACH_MUL, 64.0);
    float floodShare = 1.0 - smoothstep(floodReach - 8.0, floodReach - 1.0,
                                        float(max(offset.x, max(offset.y, offset.z))));
    if (!IsNether()) {
        vec3 glow = vec3(0.0);
        float floodPeak = 0.0;
        if (floodShare > 0.0) {
            vec3 flood = texture(rcFloodSampler, fract(worldPos / 128.0)).rgb;
            floodPeak = max(flood.r, max(flood.g, flood.b));
            glow = flood * floodPeak * floodShare;
        }
#ifdef RC_HANDHELD_LIGHT
        glow += RcHeldHaze(playerPos, floodPeak);
#endif
        incoming += glow * (2.0 + float(RC_LIGHT_HAZE));
    }
#endif
    return vec4(incoming, depths.x + depths.y);
}

vec4 AirMarch(vec3 dir, float marchDistance, float dither) {
    float marchEnd = min(marchDistance, AIR_MARCH_DISTANCE);
    AirRay ray = AirRaySetup(vec3(0.0), dir);
    int steps = clamp(4 + int(marchEnd * 0.5), 4, AIR_STEPS);

    vec3 scatter = vec3(0.0);
    float transmittance = 1.0;
#ifdef SHAFTS_IN_AIR
    float litLength = 0.0;
    float beam = 0.0;
#endif
    for (int i = 0; i < steps; i++) {
        float s0 = float(i) / float(steps);
        float s1 = float(i + 1) / float(steps);
        float t0 = marchEnd * s0 * s0;
        float t1 = marchEnd * s1 * s1;
        float visibility;
        vec4 air = AirSegment(ray, vec3(0.0), dir, t0, t1, dither, visibility);
#ifdef SHAFTS_IN_AIR
        beam = ShaftSegment(t0, t1, visibility, litLength);
#endif
        float segment = exp(-air.a);
        scatter += transmittance * air.rgb * (1.0 - segment);
        transmittance *= segment;
    }
#ifdef SHAFTS_IN_AIR
    scatter += ray.shaftColor * beam;
#endif
    return vec4(scatter, transmittance);
}

#endif
