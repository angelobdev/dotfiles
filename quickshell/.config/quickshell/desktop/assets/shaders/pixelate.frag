#version 440
// A picture in large square cells, each the mean of what is under it (capture/Mark.qml).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cell;    // logical pixels, as the size is
    vec2 extent;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 first = floor(qt_TexCoord0 * extent / cell) * cell;
    vec2 size = min(vec2(cell), extent - first);
    vec4 sum = vec4(0.0);
    for (int y = 0; y < 8; ++y)
        for (int x = 0; x < 8; ++x)
            sum += texture(source, (first + (vec2(x, y) + 0.5) / 8.0 * size) / extent);
    fragColor = sum / 64.0 * qt_Opacity;
}
