#version 440
// A piece of a picture with rounded corners, pixel by pixel: nothing is filtered (capture/CaptureWindow.qml).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float corner;  // in pixels of the picture, as the size is
    vec2 extent;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 p = qt_TexCoord0 * extent;
    vec2 q = abs(p - extent * 0.5) - extent * 0.5 + corner;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
    float inside = corner > 0.0 ? clamp(0.5 - d, 0.0, 1.0) : 1.0;
    ivec2 last = textureSize(source, 0) - 1;
    fragColor = texelFetch(source, clamp(ivec2(p), ivec2(0), last), 0) * inside * qt_Opacity;
}
