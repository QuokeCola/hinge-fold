#version 440
// Easter egg: the iPhone Duo failure pattern drawn over the live desktop.
// A line down the centre (where the fold would be), bright below the junction,
// and a pair of white/green lines running from the centre to the right edge.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float grow;     // 0..1 damage spreading
    float seed;
    float time;     // seconds, for flicker
    float aspect;
    float widthPx;
    float heightPx;
};

float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.0) * 43758.5453); }
void over(inout vec4 dst, vec3 c, float a) { dst = vec4(c * a, a) + dst * (1.0 - a); }

void main() {
    vec2 uv = qt_TexCoord0;
    float dx = abs(uv.x - 0.5) * widthPx;                 // px from the centre line
    float lineY = 0.58 + 0.12 * fract(seed * 0.37);       // height of the side line
    float dy = abs(uv.y - lineY) * heightPx;              // px from the side line
    const float flick = 1.0;   // steady, no flicker
    vec4 o = vec4(0.0);

    // centre line: black above the junction, bright pale cyan from it down to the edge
    float below = step(lineY, uv.y);
    float reachV = step(abs(uv.y - lineY), grow * 1.2);
    float core = smoothstep(3.2, 1.2, dx) * reachV;
    float halo = exp(-dx / 9.0) * reachV;
    over(o, vec3(0.3, 1.0, 0.9), halo * 0.6 * below);
    over(o, mix(vec3(0.0), vec3(0.88, 1.0, 0.98), below), core);   // dead black above the junction

    // side lines: centre -> right edge, three thick cyan bars with dead bands between
    float reachH = step(0.5, uv.x) * step(uv.x, 0.5 + 0.5 * grow);
    float along = (uv.x - 0.5) * 2.0;
    float sy = (uv.y - lineY) * heightPx;                 // signed px from the middle
    float spread = 1.0 + 0.6 * along;                     // bars fan out toward the edge
    vec3 offs = vec3(-17.0, -3.0, 19.0) * spread;
    vec3 half_ = vec3(3.0, 5.5, 3.5);                     // half thickness of each bar, px
    float band = step(offs.x, sy) * step(sy, offs.z);
    over(o, vec3(0.0), band * reachH * 0.7);              // dead pixels between the bars
    for (int i = 0; i < 3; i++) {
        float dn = abs(sy - offs[i]);
        over(o, vec3(0.2, 1.0, 0.9), exp(-max(dn - half_[i], 0.0) / 7.0) * reachH * 0.7 * flick);
        over(o, vec3(0.55, 1.0, 0.97), smoothstep(half_[i] + 1.0, half_[i], dn) * reachH * flick);
        over(o, vec3(1.0), smoothstep(half_[i] * 0.5, 0.0, dn) * reachH * 0.8 * flick);
    }

    // hot spot where the two meet
    float j = length(vec2(dx, dy));
    over(o, vec3(0.8, 1.0, 0.9), exp(-j / 14.0) * 0.9 * step(0.02, grow));

    fragColor = o * qt_Opacity;
}
