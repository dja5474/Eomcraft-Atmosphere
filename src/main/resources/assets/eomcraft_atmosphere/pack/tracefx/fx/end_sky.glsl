uniform float time;

const vec3 HOLE = vec3(0.7071, 0.3420, 0.6180);

float SkyHash(vec3 p) {
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.x + p.y) * p.z);
}

float SkyNoise(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    vec2 e = vec2(0.0, 1.0);
    return mix(mix(mix(SkyHash(i), SkyHash(i + e.yxx), f.x), mix(SkyHash(i + e.xyx), SkyHash(i + e.yyx), f.x), f.y),
               mix(mix(SkyHash(i + e.xxy), SkyHash(i + e.yxy), f.x), mix(SkyHash(i + e.xyy), SkyHash(i + e.yyy), f.x), f.y), f.z);
}

float SkyFbm(vec3 p) {
    return 0.50 * SkyNoise(p) + 0.27 * SkyNoise(p * 2.1 + 5.2) + 0.15 * SkyNoise(p * 4.3 + 9.7) + 0.08 * SkyNoise(p * 8.9 + 2.9);
}

/** Clouds of gas with clear shapes: almost black, then violet, magenta and pink, with teal in some places. */
vec3 EndNebula(vec3 dir) {
    vec3 p = dir * 2.4 + vec3(3.1, 0.0, 1.7);
    float drift = time * 0.004;
    vec3 bend = vec3(SkyNoise(p * 1.3 + drift), SkyNoise(p * 1.3 + 17.0), SkyNoise(p * 1.3 + 41.0)) - 0.5;
    vec3 curl = vec3(SkyNoise(p * 3.4 + 7.0), SkyNoise(p * 3.4 + 23.0), SkyNoise(p * 3.4 + 51.0)) - 0.5;
    p += bend * 1.9 + curl * 0.75;
    float gas = SkyFbm(p);
    float amount = smoothstep(0.45, 0.78, gas);
    float cool = smoothstep(0.58, 0.74, SkyNoise(dir * 2.6 + bend * 1.5 + 63.0)) * 0.85;
    vec3 color = mix(vec3(0.010, 0.004, 0.030), vec3(0.17, 0.05, 0.50), smoothstep(0.0, 0.30, amount));
    color = mix(color, mix(vec3(0.55, 0.13, 0.85), vec3(0.04, 0.32, 0.52), cool), smoothstep(0.25, 0.60, amount));
    color = mix(color, mix(vec3(0.88, 0.36, 0.84), vec3(0.12, 0.52, 0.66), cool), smoothstep(0.60, 1.0, amount));
    return color * (0.9 + 0.1 * SkyNoise(p * 6.0));
}

/** Stars on the six sides of a cube, single pixels and small crosses. */
vec3 EndStars(vec3 dir, float cells, float share, float size) {
    vec3 a = abs(dir);
    vec3 side = a.x > a.y && a.x > a.z ? vec3(dir.yz / a.x, sign(dir.x))
            : (a.y > a.z ? vec3(dir.xz / a.y, 2.0 * sign(dir.y)) : vec3(dir.xy / a.z, 3.0 * sign(dir.z)));
    vec2 grid = side.xy * cells;
    vec2 cell = floor(grid);
    vec3 key = vec3(cell, side.z * 17.0 + cells);
    float pick = SkyHash(key + 0.5);
    if (pick > share) {
        return vec3(0.0);
    }
    vec2 place = vec2(SkyHash(key + 3.5), SkyHash(key + 7.5)) * 0.6 + 0.2;
    ivec2 p = abs(ivec2(round((fract(grid) - place) / size)));
    int far = max(p.x, p.y);
    int reach = pick < share * 0.12 ? 3 : (pick < share * 0.35 ? 1 : 0);
    if (min(p.x, p.y) > 0 || far > reach) {
        return vec3(0.0);
    }
    float tone = SkyHash(key + 11.5);
    float twinkle = 0.65 + 0.35 * sin(time * (0.5 + 2.0 * tone) + tone * 40.0);
    vec3 color = tone < 0.3 ? vec3(0.45, 0.90, 1.00) : (tone < 0.55 ? vec3(1.00, 0.60, 0.95) : vec3(0.95, 0.92, 1.00));
    return color * twinkle * (1.0 - 0.28 * float(far));
}

/** The gas around the hole, seen from one side or the other. xyz: color, w: how much it covers. */
vec4 HoleDisc(vec3 at, vec3 view, float radius) {
    float edge = smoothstep(1.9, 2.7, radius) * (1.0 - smoothstep(4.5, 9.5, radius));
    if (edge <= 0.0) {
        return vec4(0.0);
    }
    // The inner parts run ahead. Two layers that take turns keep the streaks from winding up.
    float angle = atan(at.z, at.x);
    float streaks = 0.0;
    for (int i = 0; i < 2; i++) {
        float turn = fract(time / 40.0 + 0.5 * float(i));
        float spin = angle + turn * 40.0 * 0.9 / (radius * sqrt(radius));
        streaks += (1.0 - abs(turn * 2.0 - 1.0)) * SkyNoise(vec3(radius * 3.2 + 13.0 * float(i), cos(spin) * 1.8, sin(spin) * 1.8));
    }
    // Gold where it passes in front of the hole, white and pink where its light comes around the hole.
    float near = smoothstep(-0.15, 0.55, -dot(at, view) / radius);
    vec3 pale = mix(vec3(1.00, 0.98, 1.00), vec3(1.00, 0.58, 0.96), smoothstep(3.6, 7.5, radius));
    vec3 gold = mix(vec3(1.00, 0.84, 0.56), vec3(0.98, 0.52, 0.80), smoothstep(4.0, 7.5, radius));
    return vec4(mix(pale, gold, near) * (0.70 + 0.42 * streaks), edge * mix(0.95, 0.80 + 0.2 * streaks, near));
}

vec3 EndSky(vec3 dir) {
    // Everything around the hole is measured in its radius. Seen from here, its shadow is 2.6 wide.
    const float AWAY = 20.0;
    const float REACH = 12.0;
    vec3 hole = normalize(HOLE);
    float along = dot(dir, hole) * AWAY;
    vec3 closest = dir * along - hole * AWAY;
    float miss = length(closest);
    float dim = mix(0.35, 1.0, smoothstep(-0.5, 0.05, dir.y));
    vec3 look = dir;
    vec4 disc = vec4(0.0);
    bool swallowed = false;
    if (along > 0.0 && miss < REACH) {
        // Follows the light back past the hole, which bends its way.
        vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), hole));
        vec3 up = cross(hole, right);
        vec3 top = normalize(up + 0.24 * right - 0.24 * hole);
        vec3 side = normalize(cross(top, hole));
        vec3 depth = cross(side, top);
        vec3 at = closest - dir * sqrt(REACH * REACH - miss * miss);
        vec3 way = dir;
        vec3 turning = cross(at, way);
        float bend = 1.5 * dot(turning, turning);
        float height = dot(at, top);
        for (int i = 0; i < 72; i++) {
            float r = length(at);
            if (r < 1.02) {
                swallowed = true;
                break;
            }
            if (r > REACH + 0.5 || disc.a > 0.97) {
                break;
            }
            float pace = clamp(0.16 * (r - 0.6), 0.05, 1.1);
            // Half of the turn before the step and half after it.
            way -= at * (bend / (r * r * r * r * r)) * pace * 0.5;
            vec3 next = at + way * pace;
            float r2 = length(next);
            way -= next * (bend / (r2 * r2 * r2 * r2 * r2)) * pace * 0.5;
            float height2 = dot(next, top);
            if (height * height2 < 0.0) {
                vec3 hit = mix(at, next, height / (height - height2));
                vec4 gas = HoleDisc(vec3(dot(hit, side), 0.0, dot(hit, depth)), vec3(0.0, 0.0, dot(hole, depth)), length(hit));
                disc += vec4(gas.rgb * gas.a, gas.a) * (1.0 - disc.a);
            }
            at = next;
            height = height2;
        }
        look = normalize(mix(normalize(way), dir, smoothstep(0.55, 0.98, miss / REACH)));
    }
    vec3 color = vec3(0.004, 0.002, 0.010);
    if (!swallowed) {
        color = EndNebula(look);
        color += EndStars(look, 34.0, 0.16, 0.028) + 0.55 * EndStars(look, 90.0, 0.10, 0.06);
        color *= dim;
        if (along > 0.0) {
            // This close, the whole sky is squeezed into a thin ring. A smooth glow is calmer than its flicker.
            color = mix(vec3(0.95, 0.72, 0.95), color, smoothstep(2.7, 4.4, miss));
            color += vec3(0.62, 0.30, 0.78) * exp(-max(miss - 2.6, 0.0) * 0.36) * 0.70;
        }
    }
    return color * (1.0 - disc.a) + disc.rgb;
}
