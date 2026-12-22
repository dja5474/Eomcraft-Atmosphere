// For every column of blocks around the camera: how high rain can fall, and what falls there.
uniform sampler2D columnMap;

const float KIND_RAIN = 1.0;
const float KIND_SNOW = 2.0;
const float KIND_SAND = 3.0;

/** x: the height of the ground from the camera, y: what falls. */
vec2 Column(vec2 rel) {
    ivec2 block = cameraBlock.xz + ivec2(floor(cameraFract.xz + rel));
    vec2 found = texelFetch(columnMap, block & 127, 0).rg;
    return vec2(found.x - float(cameraBlock.y) - cameraFract.y, found.y);
}
