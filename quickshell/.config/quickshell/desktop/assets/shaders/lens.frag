#version 440
// A piece of frosted glass over other items of the same window (components/GlassLens.qml): the lens of
// desktop-hypr (native/desktop-hypr/glass-shaders.hpp), which only bends what is behind the whole surface, with the
// same numbers.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float corner;
    float dpr;
    float blurRadius;
    float refraction;
    float rim;
    float clarity;
    float chroma;
    float glow;
    float brightness;
    float dim;
    float boost;
    float saturation;
    vec2 extent;   // the piece, in logical pixels
    vec2 origin;   // where it is over the backdrop
    vec2 backdrop; // the size of the backdrop
    vec4 tint;     // premultiplied, as Qt passes a colour
};
layout(binding = 1) uniform sampler2D source;
float edge(vec2 p) {
    vec2 size = extent * dpr;
    float r = min(corner * dpr, min(size.x, size.y) * 0.5);
    vec2 q = abs(p - size * 0.5) - size * 0.5 + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
// The same distance, round going inward: the lens has no crease along the diagonals.
float depthAt(vec2 p) {
    vec2 size = extent * dpr;
    vec2 a = size * 0.5 - abs(p - size * 0.5);
    float r = min(max(corner, rim) * dpr, min(size.x, size.y) * 0.5);
    if (a.x > r || a.y > r)
        return min(a.x, a.y);
    return r - length(max(vec2(r) - a, 0.0));
}
vec3 frosted(vec2 p, float sharp) {
    vec2 whole = backdrop * dpr;
    float radius = blurRadius * dpr * (1.0 - 0.8 * sharp);
    vec2 at = origin * dpr + p;
    if (radius < 0.3)
        return textureLod(source, at / whole, 0.0).rgb;
    float level = max(0.0, log2(radius * 0.34));
    vec3 sum = vec3(0.0);
    float weights = 0.0;
    for (int i = 0; i < 56; i++) {
        float f = (float(i) + 0.5) / 56.0;
        float angle = float(i) * 2.39996;
        float w = exp(-2.2 * f);
        sum += w * textureLod(source, clamp((at + sqrt(f) * radius * vec2(cos(angle), sin(angle))) / whole, 0.0005, 0.9995), level).rgb;
        weights += w;
    }
    return sum / weights;
}
void main() {
    vec2 p = qt_TexCoord0 * extent * dpr;
    float inside = clamp(0.5 - edge(p), 0.0, 1.0);
    float depth = max(depthAt(p), 0.0);
    float width = min(rim, min(extent.x, extent.y) * 0.5) * dpr;
    vec2 inward = vec2(depthAt(p + vec2(1.0, 0.0)) - depthAt(p - vec2(1.0, 0.0)), depthAt(p + vec2(0.0, 1.0)) - depthAt(p - vec2(0.0, 1.0)));
    inward = length(inward) > 1e-4 ? normalize(inward) : vec2(0.0, 1.0);
    float up = 1.0 - clamp(depth / width, 0.0, 1.0);
    float near = exp(-depth / (0.35 * width));
    vec2 bend = inward * refraction * 0.92 * width * pow(up, 1.5) / 1.5;
    float sharp = clarity * smoothstep(0.35, 1.0, up);
    vec3 color;
    if (length(bend) > 0.05) {
        color = vec3(frosted(p + bend * (1.0 - chroma * 0.25), sharp).r, frosted(p + bend, sharp).g, frosted(p + bend * (1.0 + chroma * 0.25), sharp).b);
    } else {
        color = frosted(p, sharp);
    }
    const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
    float own = dot(color, luma);
    color = mix(vec3(own), color, saturation);
    float broad = dot(textureLod(source, clamp((origin + p / dpr) / backdrop, 0.01, 0.99), 5.5).rgb, luma);
    float light = mix(broad, own, 0.65);
    float over = max(light - 0.25, 0.0) / (0.75 * max(light, 0.001));
    float lift = 1.0 - smoothstep(0.25, 1.0, light);
    color *= brightness * (1.0 - dim * over);
    color += boost * lift * 0.5;
    color = color * (1.0 - tint.a) + tint.rgb;
    float facing = dot(-inward, normalize(vec2(-0.55, -0.83)));
    color += near * near * glow * 0.15 * (0.6 + 0.8 * max(facing, 0.0));
    color *= 1.0 - near * near * 0.10 * max(-facing, 0.0);
    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0) * inside * qt_Opacity;
}
