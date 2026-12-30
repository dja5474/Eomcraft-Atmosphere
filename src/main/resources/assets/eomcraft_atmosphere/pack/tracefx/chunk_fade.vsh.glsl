// Chunks Fade In adds its code to the chunk shaders at fixed places. These are the places it looks for, in the order in
// which it needs them: a version line, the last uniform, and further down _vert_init.
vec3 _get_draw_translation(uint pos) {
    return vec3(uvec3(pos) >> uvec3(5u, 0u, 2u) & uvec3(7u, 3u, 7u)) * 16.0;
}
// #version 330 core
uniform float tfxFadeAnchor;
