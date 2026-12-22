#include "/lib/settings.glsl"
#include "/lib/common/block_ids.glsl"

in vec2 mc_Entity;
in vec4 at_midBlock;

uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferModelView;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;

out vec2 lmcoord;
out vec2 texcoord;
out vec4 glcolor;
out vec3 worldPosition;
out vec3 normal;
flat out float isWater;
flat out float isPortal;
out float waterFlowness;
out float waterFalling;

#ifdef FORWARD_BLOCK_LIGHT
out vec3 blockLightPlayer;
#endif

float WaterSurfaceRise(vec3 playerPosition) {
#ifdef WATER_VERTEX_WAVES
    vec3 worldPos = playerPosition + cameraPosition;
    float t = frameTimeCounter;
    vec2 xz = worldPos.xz;
    float waveA = sin(dot(xz, vec2( 0.86, -1.70)) - t * 3.619813);
    float waveB = sin(dot(xz, vec2( 0.60, -1.35)) - t * 3.050836);
    float chop = sin(dot(xz, vec2( 0.90,  1.95)) + t * 3.220132);
    return (waveA + waveB * 0.82) * 0.0132 + chop * 0.0035 - 0.05;
#else
    return -0.05;
#endif
}

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor = gl_Color;

    isWater = mc_Entity.x == BLOCK_WATER ? 1.0 : 0.0;
    isPortal = mc_Entity.x == BLOCK_PORTAL ? 1.0 : 0.0;
    normal = normalize((gbufferModelViewInverse * vec4(gl_NormalMatrix * gl_Normal, 0.0)).xyz);

    vec4 viewPosition = gl_ModelViewMatrix * gl_Vertex;
    vec4 playerPosition = gbufferModelViewInverse * viewPosition;
    float heightInBlock = 0.5 - at_midBlock.y / 64.0;
    waterFlowness = smoothstep(0.875, 0.80, heightInBlock);
    waterFalling = step(0.95, heightInBlock);
    if (isWater > 0.5 && heightInBlock > 0.03 && heightInBlock < 0.97) {
        playerPosition.y += WaterSurfaceRise(playerPosition.xyz);
    }
    gl_Position = gl_ProjectionMatrix * gbufferModelView * playerPosition;
    worldPosition = playerPosition.xyz + cameraPosition;
#ifdef FORWARD_BLOCK_LIGHT
    blockLightPlayer = playerPosition.xyz;
#endif
}
