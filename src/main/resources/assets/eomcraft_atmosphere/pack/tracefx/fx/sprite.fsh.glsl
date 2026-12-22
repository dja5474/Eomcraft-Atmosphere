#include "/tracefx/fx/depth.glsl"

in vec2 local;
flat in vec4 tint;
flat in int shape;
out vec4 color;

void main() {
    HideBehindWorld();
    float alpha = tint.a;
    vec3 rgb = tint.rgb;
    if (shape == 10) {
        // A star of 9 by 9 pixels with long thin arms.
        ivec2 p = abs(ivec2(floor(local * 8.999)) - 4);
        int far = max(p.x, p.y);
        int near = min(p.x, p.y);
        if (near > 1 || (near == 1 && far > 1)) {
            discard;
        }
        float arm = near == 1 ? 0.35 : 1.0 - 0.2 * float(far);
        rgb = mix(rgb, vec3(1.0), far == 0 ? 0.85 : (far == 1 && near == 0 ? 0.45 : 0.0));
        alpha *= arm;
    } else if (shape == 6) {
        ivec2 p = abs(ivec2(floor(local * 2.999)) - 1);
        if (p.x + p.y > 1) {
            discard;
        }
        rgb = p.x + p.y == 0 ? mix(rgb, vec3(1.0), 0.7) : rgb;
    } else if (shape == 7) {
        // Four pixels, two of them hotter.
        ivec2 p = ivec2(floor(local * 1.999));
        rgb = p.x == p.y ? mix(rgb, vec3(1.0, 0.97, 0.80), 0.6) : rgb * 0.72;
    } else if (shape == 8) {
        ivec2 p = ivec2(floor(local * 4.999));
        if ((0x04EFE64 >> (p.y * 5 + p.x) & 1) == 0) {
            discard;
        }
    } else if (shape > 0) {
        // Snowflakes of 5 by 5 pixels.
        ivec2 p = abs(ivec2(floor(local * 4.999)) - 2);
        int far = max(p.x, p.y);
        int near = min(p.x, p.y);
        bool on;
        if (shape == 1) {
            on = near == 0 && far < 2;
        } else if (shape == 2) {
            on = near == 0;
        } else if (shape == 3) {
            on = (p.x == p.y && far > 0) || (near == 0 && far == 1);
        } else if (shape == 4) {
            on = (near == 1 && far == 2) || far == 0;
        } else {
            on = far < 2;
        }
        if (!on) {
            discard;
        }
    }
    color = vec4(rgb, alpha);
}
