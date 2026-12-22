#ifndef HASH_GLSL
#define HASH_GLSL

uint HashBits(ivec3 key) {
    uvec3 u = uvec3(key);
    uint h = u.x * 0x8da6b343u ^ u.y * 0xd8163841u ^ u.z * 0xcb1ab31fu;
    h ^= h >> 16u;
    h *= 0x7feb352du;
    h ^= h >> 15u;
    h *= 0x846ca68bu;
    h ^= h >> 16u;
    return h;
}

float HashUnit(uint bits) {
    return float(bits & 0xFFFFu) / 65536.0;
}

float Bayer4(ivec2 p) {
    ivec2 low = p & 1;
    ivec2 high = (p >> 1) & 1;
    int rank = 4 * (((low.x ^ low.y) << 1) + low.y) + ((high.x ^ high.y) << 1) + high.y;
    return (float(rank) + 0.5) / 16.0;
}

#endif
