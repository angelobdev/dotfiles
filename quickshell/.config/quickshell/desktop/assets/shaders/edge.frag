#version 440
// The light on the edge of a piece of glass and the shadow around it (components/GlassEdge.qml). The glass itself is
// drawn behind the surface by desktop-hypr, or by lens.frag inside a window of the shell.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float margin;  // room for the shadow around the piece
    float corner;
    float dpr;     // device pixels in a logical one
    float bevel;
    float hairline;
    float shadow;
    vec2 extent;   // the piece and its margins
};
float edge(vec2 p) {
    vec2 size = (extent - 2.0 * margin) * dpr;
    float r = min(corner * dpr, min(size.x, size.y) * 0.5);
    vec2 q = abs(p - extent * dpr * 0.5) - size * 0.5 + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
void main() {
    vec2 p = qt_TexCoord0 * extent * dpr;
    float d = edge(p);
    float inside = clamp(0.5 - d, 0.0, 1.0);
    // Under 0.26, from where a surface is glass (plugins.lua).
    float s = smoothstep(26.0 * dpr, -10.0 * dpr, edge(p - vec2(0.0, 6.0 * dpr)));
    float dark = min(shadow * s * s, 0.25) * smoothstep(-1.0, 1.0, d) * (1.0 - inside);
    // Lit from the top left, and from the far side through the glass.
    vec2 n = vec2(edge(p + vec2(1.0, 0.0)) - edge(p - vec2(1.0, 0.0)), edge(p + vec2(0.0, 1.0)) - edge(p - vec2(0.0, 1.0)));
    n = length(n) > 1e-4 ? normalize(n) : vec2(0.0, -1.0);
    float facing = dot(n, normalize(vec2(-0.55, -0.83)));
    float lit = 0.35 + 0.65 * facing * facing;
    float line = smoothstep(-2.6 * dpr, -0.4 * dpr, d) * lit * bevel;
    float hair = smoothstep(-1.5 * dpr, -0.9 * dpr, d) * hairline * (0.55 + 0.45 * lit);
    float light = (1.0 - (1.0 - line) * (1.0 - hair)) * inside;
    fragColor = vec4(vec3(light), light + dark * (1.0 - light)) * qt_Opacity;
}
