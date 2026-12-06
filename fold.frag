#version 440
// Hinge fold: the desktop stays on the plane the screen rested on, and we draw
// what the eye sees through the glass as the panel tilts toward it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float tilt;     // radians the lid has closed from rest
    float aspect;   // width / height
    float eye;      // eye distance, in screen heights
    float blurK;    // blur radius (screen heights) per unit gap
    float shadeK;   // light lost per unit gap
    float heightPx; // texture height in pixels
};
layout(binding = 1) uniform sampler2D source;

const int TAPS = 24;
const float GOLDEN = 2.39996323;

void main() {
    float v = 1.0 - qt_TexCoord0.y;              // height above the hinge
    float x = (qt_TexCoord0.x - 0.5) * aspect;
    float gap = v * sin(tilt);                   // glass-to-desktop distance
    float t = eye / max(eye - gap, 1e-3);
    vec2 hit = vec2(x * t, 0.5 + t * (v * cos(tilt) - 0.5));
    vec2 uv = vec2(hit.x / aspect + 0.5, 1.0 - hit.y);

    float r = blurK * gap;                       // in screen heights
    float rPx = r * heightPx;
    float lod = log2(max(1.0, rPx * 0.45));
    vec3 acc = vec3(0.0);
    for (int i = 0; i < TAPS; i++) {
        float f = sqrt((float(i) + 0.5) / float(TAPS));
        float a = float(i) * GOLDEN;
        vec2 o = vec2(cos(a) / aspect, sin(a)) * r * f;
        vec2 p = uv + o;
        vec2 in01 = step(vec2(0.0), p) * step(p, vec2(1.0));
        acc += textureLod(source, p, lod).rgb * in01.x * in01.y; // misses come back black
    }
    vec3 col = acc / float(TAPS) * exp(-shadeK * gap);
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
