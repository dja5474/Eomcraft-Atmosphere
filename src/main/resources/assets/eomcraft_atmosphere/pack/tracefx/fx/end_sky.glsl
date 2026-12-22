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

vec3 EndSky(vec3 dir) {
    const float SHADOW = 0.105;
    vec3 hole = normalize(HOLE);
    float along = dot(dir, hole);
    vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), hole));
    vec3 up = cross(hole, right);
    // The disc is seen from slightly above and leans to one side.
    float lean = 0.24;
    vec2 q = vec2(dot(dir, right), dot(dir, up)) / max(along, 0.05);
    q = mat2(cos(lean), -sin(lean), sin(lean), cos(lean)) * q;
    float r = length(q);
    bool front = along > 0.0;
    vec3 look = dir;
    if (front && r < 1.2) {
        // Light passes the hole on a curve, so the sky behind it moves outwards.
        float bend = 0.85 * SHADOW * SHADOW / max(r, SHADOW * 0.8);
        look = normalize(dir - normalize(dir - hole * along + 1.0e-5) * bend);
    }
    vec3 color = EndNebula(look);
    color += EndStars(look, 34.0, 0.16, 0.028) + 0.55 * EndStars(look, 90.0, 0.10, 0.06);
    color *= mix(0.35, 1.0, smoothstep(-0.5, 0.05, dir.y));
    if (!front || r > 1.2) {
        return color;
    }

    float glow = exp(-max(r - SHADOW, 0.0) * 7.0);
    color += vec3(0.62, 0.30, 0.78) * glow * 0.75;
    // The far half of the disc is bent into a ring around the shadow.
    float spin = time * 0.05;
    float angle = atan(q.y, q.x);
    float ring = smoothstep(SHADOW, SHADOW * 1.04, r) * (1.0 - smoothstep(SHADOW * 1.35, SHADOW * 2.15, r));
    float bands = 0.72 + 0.28 * SkyNoise(vec3(r * 95.0, cos(angle + spin) * 1.6, sin(angle + spin) * 1.6));
    vec3 hot = mix(vec3(1.00, 0.97, 0.98), vec3(1.00, 0.62, 0.95), smoothstep(SHADOW * 1.15, SHADOW * 2.0, r));
    color = mix(color, hot * bands * 1.05, ring * 0.95);
    if (r < SHADOW) {
        color = vec3(0.004, 0.002, 0.010);
    }
    // The near half crosses in front of it, thin and wide.
    vec2 flat2 = vec2(q.x, q.y / 0.17 + 0.26);
    float span = length(flat2);
    float disc = smoothstep(SHADOW * 1.15, SHADOW * 1.5, span) * (1.0 - smoothstep(SHADOW * 2.2, SHADOW * 4.6, span));
    disc *= q.y < 0.0 || r > SHADOW * 1.02 ? 1.0 : 0.0;
    float swirl = 0.65 + 0.35 * SkyNoise(vec3(span * 60.0, atan(flat2.y, flat2.x) * 2.0 + spin * 3.0, 4.0));
    vec3 warm = mix(vec3(1.00, 0.86, 0.62), vec3(0.98, 0.50, 0.95), smoothstep(SHADOW * 1.6, SHADOW * 3.6, span));
    color = mix(color, warm * swirl, disc * 0.85);
    return color;
}
