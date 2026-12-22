#include "/tracefx/fx/common.glsl"
#include "/tracefx/fx/columns.glsl"

// Rain drops and grains carried by the wind: thin quads along the way they move.
uniform vec3 box;
uniform vec3 origin;
uniform int lap;
uniform vec3 velocity;
uniform float kind;
uniform vec2 widths;
uniform vec2 lengths;
uniform vec4 colorA;
uniform vec4 colorB;

out vec2 local;
out vec4 tint;

void main() {
    vec3 r = Random(gl_InstanceID, 7, int(kind));
    vec3 rel;
    rel.y = mod(r.y * box.y - origin.y + box.y * 0.5, box.y) - box.y * 0.5;
    // Every time a drop starts again at the top, it gets another place.
    int turn = int(round((rel.y - r.y * box.y + origin.y) / box.y)) + lap;
    vec3 r2 = Random(gl_InstanceID, turn & 4095, 3 + int(kind));
    rel.xz = mod(r2.xy * box.xz - origin.xz + box.xz * 0.5, box.xz) - box.xz * 0.5;

    vec3 along = normalize(velocity);
    float size = mix(lengths.x, lengths.y, r2.z);
    vec2 column = Column(rel.xz);
    vec3 head = rel;
    vec3 tail = rel - along * size;
    if (kind == KIND_RAIN && head.y < column.x && tail.y > column.x) {
        head = mix(tail, head, (tail.y - column.x) / (tail.y - head.y));
    }
    float reach = length(rel / (box * 0.5));
    float alpha = (1.0 - smoothstep(0.65, 1.0, reach)) * smoothstep(0.6, 2.5, length(rel));
    if (column.y != kind || head.y < column.x || alpha <= 0.0) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        local = vec2(0.0);
        tint = vec4(0.0);
        return;
    }
    vec2 corner = Corner();
    vec3 at = mix(tail, head, corner.y);
    vec3 side = normalize(cross(along, rel + vec3(1.0e-4)));
    at += side * (corner.x - 0.5) * mix(widths.x, widths.y, r.z * r.z);
    local = corner;
    tint = mix(colorA, colorB, r.x);
    tint.a *= alpha;
    gl_Position = viewProj * vec4(at, 1.0);
}
