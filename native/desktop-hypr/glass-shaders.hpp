#pragma once

// The look is that of Hyprglass (BSD-3, see LICENSE), with the same numbers; assets/shaders/lens.frag of the shell draws
// the same glass inside a window.
namespace Glass::Shaders {
    inline constexpr const char* VERTEX = R"(#version 300 es
void main() {
    gl_Position = vec4(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0, 0.0, 1.0);
}
)";

    // One direction of a Gaussian, two texels a tap. The first direction also shrinks the picture.
    inline constexpr const char* BLUR = R"(#version 300 es
precision highp float;
uniform sampler2D tex;
uniform vec2 pixel;     // one pixel of the target, in the source
uniform vec2 direction; // one texel of the blur, in the source
uniform float sigma;    // in those texels
layout(location = 0) out vec4 fragColor;
void main() {
    vec2 at = gl_FragCoord.xy * pixel;
    vec3 sum = texture(tex, at).rgb;
    float weights = 1.0;
    if (sigma > 0.05) {
        int reach = int(ceil(sigma * 2.6));
        for (int i = 1; i <= reach; i += 2) {
            float a = float(i), b = a + 1.0;
            float wa = exp(-0.5 * a * a / (sigma * sigma)), wb = exp(-0.5 * b * b / (sigma * sigma));
            float w = wa + wb;
            vec2 off = direction * (a * wa + b * wb) / w;
            sum += w * (texture(tex, at + off).rgb + texture(tex, at - off).rgb);
            weights += 2.0 * w;
        }
    }
    fragColor = vec4(sum / weights, 1.0);
}
)";

    // How far each texel is from the outline of what the surface draws, one axis at a time: the first pass reads the
    // surface, the second leaves the signed distance in pixels, negative inside.
    inline constexpr const char* DISTANCE = R"(#version 300 es
precision highp float;
precision highp int;
uniform highp sampler2D tex;
uniform int first;
uniform ivec2 size;
uniform int reach;
uniform float threshold;
uniform float texel;
layout(location = 0) out vec4 fragColor;
const float FAR = 16384.0;
vec2 known(ivec2 p) {
    if (any(lessThan(p, ivec2(0))) || any(greaterThanEqual(p, size)))
        return vec2(0.0, FAR);
    if (first == 0)
        return texelFetch(tex, p, 0).rg;
    return textureLod(tex, (vec2(p) + 0.5) / vec2(size), 0.0).a >= threshold ? vec2(FAR, 0.0) : vec2(0.0, FAR);
}
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    ivec2 axis = first == 1 ? ivec2(1, 0) : ivec2(0, 1);
    vec2 best = known(p);
    for (int k = 1; k <= reach; k++) {
        float square = float(k * k);
        if (square >= max(best.x, best.y))
            break;
        best = min(best, min(known(p + axis * k), known(p - axis * k)) + square);
    }
    if (first == 1)
        fragColor = vec4(best, 0.0, 1.0);
    else
        fragColor = vec4((best.x > 0.0 ? 0.5 - sqrt(best.x) : sqrt(best.y) - 0.5) * texel, 0.0, 0.0, 1.0);
    fragColor.r = clamp(fragColor.r, -FAR, FAR);
}
)";

    // Rounds the creases where two edges meet; the second direction adds which way is out.
    inline constexpr const char* SMOOTH = R"(#version 300 es
precision highp float;
precision highp int;
uniform highp sampler2D tex;
uniform int first;
uniform float sigma;
uniform float texel;
layout(location = 0) out vec4 fragColor;
float along(ivec2 p, ivec2 axis) {
    ivec2 last = textureSize(tex, 0) - 1;
    int radius = min(int(ceil(sigma * 2.6)), 12);
    float sum = 0.0, weights = 0.0;
    for (int k = -radius; k <= radius; k++) {
        float w = exp(-0.5 * float(k * k) / (sigma * sigma));
        sum += w * texelFetch(tex, clamp(p + axis * k, ivec2(0), last), 0).r;
        weights += w;
    }
    return sum / weights;
}
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    if (first == 1) {
        fragColor = vec4(along(p, ivec2(1, 0)), 0.0, 0.0, 1.0);
        return;
    }
    ivec2 down = ivec2(0, 1);
    vec2 out_ = vec2(along(p + ivec2(1, 0), down) - along(p - ivec2(1, 0), down), along(p + down, down) - along(p - down, down));
    fragColor = vec4(along(p, down), out_ / (2.0 * texel), 1.0);
}
)";

    // How thick the piece is where each texel looks: from it inwards to the middle, so that the lens of a small button is
    // not as wide as that of a card, and a piece does not take the size of the one next to it.
    inline constexpr const char* THICKNESS = R"(#version 300 es
precision highp float;
uniform highp sampler2D tex;
uniform float rim;   // pixels
uniform float texel;
layout(location = 0) out vec4 fragColor;
void main() {
    vec2 size = vec2(textureSize(tex, 0));
    vec4 here = texelFetch(tex, ivec2(gl_FragCoord.xy), 0);
    float most = max(-here.r, 0.0);
    vec2 inward = length(here.gb) > 0.05 ? -normalize(here.gb) : vec2(0.0);
    for (int i = 1; i <= 24; i++) {
        float depth = -textureLod(tex, (gl_FragCoord.xy + inward * rim * float(i) / 24.0 / texel) / size, 0.0).r;
        if (depth < most - texel)
            break;
        most = max(most, depth);
    }
    fragColor = vec4(here.rgb, min(most, rim));
}
)";

    inline constexpr const char* GLASS = R"(#version 300 es
precision highp float;
uniform sampler2D behind;  // as it is
uniform sampler2D blurred;
uniform sampler2D soft;     // hardly blurred, for the edge
uniform highp sampler2D field;   // of a surface of the shell: distance and which way is out
uniform sampler2D surface;
uniform int shape;         // 0 the box, 1 what the surface draws, 2 not known
uniform vec4 box;          // of the window or surface, in pixels
uniform float radius;
uniform float power;
uniform float scale;
uniform float threshold;
uniform float refraction;  // 1 is the most that does not fold
uniform float rim;         // the curved part, in pixels
uniform float height;      // how deep it is: more bends more, and further in
uniform float clarity;
uniform float reflection;
uniform float chroma;
uniform float brightness;
uniform float dim;
uniform float boost;
uniform float saturation;
uniform float contrast;
uniform float glow;
uniform float shine;
uniform float angle;
uniform float bevel;
uniform float bevelSize;
uniform float bevelShadow;
uniform float grain;
uniform vec4 tint;
layout(location = 0) out vec4 fragColor;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

float outline(vec2 p) {
    vec2 q = abs(p) - box.zw * 0.5 + radius;
    vec2 o = max(q, 0.0);
    float corner = power == 2.0 ? length(o) : pow(pow(o.x, power) + pow(o.y, power), 1.0 / power);
    return corner + min(max(q.x, q.y), 0.0) - radius;
}
// The same distance, round going inward: the lens has no crease along the diagonals.
float depthAt(vec2 p) {
    vec2 a = box.zw * 0.5 - abs(p);
    float r = min(max(radius, rim), min(box.z, box.w) * 0.5);
    return a.x > r || a.y > r ? min(a.x, a.y) : r - length(max(vec2(r) - a, 0.0));
}
vec3 seen(vec2 at, float sharp) {
    return mix(texture(blurred, at).rgb, texture(soft, at).rgb, sharp);
}
vec3 through(vec2 bend, float sharp) {
    vec2 screen = 1.0 / vec2(textureSize(behind, 0));
    if (chroma < 0.001 || dot(bend, bend) < 1.0)
        return seen((gl_FragCoord.xy + bend) * screen, sharp);
    // Six colours, not three: the fringe is a rainbow and not three copies.
    vec3 sum = vec3(0.0), weights = vec3(0.0);
    for (int i = 0; i < 6; i++) {
        float t = (float(i) + 0.5) / 6.0;
        vec3 w = max(vec3(1.0 - 2.0 * t, 1.0 - abs(2.0 * t - 1.0), 2.0 * t - 1.0), 0.0);
        sum += w * seen((gl_FragCoord.xy + bend * (1.0 + chroma * 0.5 * (t - 0.5))) * screen, sharp);
        weights += w;
    }
    return sum / weights;
}
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
void main() {
    vec4 plain = texelFetch(behind, ivec2(gl_FragCoord.xy), 0);
    fragColor = plain;
    vec2 screen = 1.0 / vec2(textureSize(behind, 0));
    vec2 uv = (gl_FragCoord.xy - box.xy) / box.zw;
    vec2 p = gl_FragCoord.xy - box.xy - box.zw * 0.5;
    float cover, distance, depth, width;
    vec2 outward;
    if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0))))
        return;
    if (shape == 2) {
        cover = 1.0;
        distance = -1e4;
        depth = 1e4;
        width = rim;
        outward = vec2(0.0);
    } else if (shape == 1) {
        cover = smoothstep(threshold, threshold + 0.03, texture(surface, uv).a);
        if (cover <= 0.0)
            return;
        vec4 at = texture(field, uv);
        distance = at.r;
        depth = max(-distance, 0.0);
        width = clamp(at.a, 1.0, rim);
        // Fades in the middle of a thin piece, where the two sides meet.
        // Averaged along the outline, more so further in: around a corner tighter than the lens the ways out would meet
        // in a point, and the picture with them.
        vec2 along = vec2(-at.b, at.g) * min(depth / width + 0.25, 1.0) * width * 0.2 / box.zw;
        vec2 way = at.gb;
        float ways = 1.0;
        for (int i = 1; i <= 8; i++) {
            float w = exp(-float(i * i) / 22.0);
            way += w * (texture(field, uv + along * float(i)).gb + texture(field, uv - along * float(i)).gb);
            ways += 2.0 * w;
        }
        way /= ways;
        outward = way / max(length(way), 0.75);
    } else {
        distance = outline(p);
        cover = clamp(0.5 - distance, 0.0, 1.0);
        depth = max(depthAt(p), 0.0);
        width = max(min(rim, min(box.z, box.w) * 0.5), 1.0);
        vec2 in_ = vec2(depthAt(p + vec2(1.0, 0.0)) - depthAt(p - vec2(1.0, 0.0)), depthAt(p + vec2(0.0, 1.0)) - depthAt(p - vec2(0.0, 1.0)));
        outward = length(in_) > 1e-4 ? -normalize(in_) : vec2(0.0);
    }

    // Thick glass with a round edge: it shows what is further in, the most along the outline. The bend loses less than a
    // pixel for each one inwards as long as refraction is not over 1, so that the picture is stretched there and never
    // folds: a real quarter of a circle would mirror it, and with it any text behind.
    float across = clamp(depth / width, 0.0, 1.0);
    float up = 1.0 - across;
    float curve = 1.0 + 1.0 / (1.0 + height);
    vec2 bend = -outward * refraction * width * pow(up, curve) / curve;
    vec3 color = through(bend, clarity * smoothstep(0.35, 1.0, up));
    // The outside, mirrored by the very edge.
    float mirror = reflection * up * up * up * step(0.5, length(outward));
    if (mirror > 0.004)
        color = mix(color, texture(blurred, (gl_FragCoord.xy + outward * (2.0 * depth + 0.35 * width)) * screen).rgb, mirror);
    float near = exp(-depth / (0.35 * width));

    // Bright things behind are dimmed and dark ones lifted, so that the text over the glass stays readable.
    float own = dot(color, LUMA);
    color = mix(vec3(own), color, saturation);
    // Neither ever turns two tones around, which drew dark lines between them.
    float over = max(own - 0.25, 0.0) / (0.75 * max(own, 0.001));
    float lift = 1.0 - smoothstep(0.25, 1.0, own);
    // Less so along the edge, which holds no text: there the glass is clear.
    float held = 1.0 - 0.45 * clarity * smoothstep(0.45, 1.0, up);
    color *= mix(1.0, brightness * (1.0 - dim * over), held);
    color += boost * lift * 0.5 * held;
    color = mix(vec3(0.5), color, contrast);
    color = mix(color, tint.rgb, tint.a);
    color += (hash(floor(p)) - 0.5) * grain * 0.1;

    vec2 light = vec2(sin(radians(angle)), -cos(radians(angle)));
    if (bevel > 0.001) {
        float width = max(bevelSize * scale, 1.0);
        float ring = (1.0 - smoothstep(-0.25 * width, 0.0, distance)) * smoothstep(-width, -0.25 * width, distance);
        float facing = clamp(0.5 - 0.5 * outward.y, 0.0, 1.0);
        color = mix(mix(color, vec3(1.0), ring * facing * bevel), vec3(0.0), ring * (1.0 - facing) * bevelShadow);
    }
    color += near * near * glow * 0.15;
    float lit = clamp(shape != 0 ? 0.5 + 0.5 * dot(outward, light) : 0.5 + dot(uv - 0.5, light), 0.0, 1.0);
    color += vec3(1.0, 0.99, 0.97) * lit * lit * near * near * shine * 0.16;
    float under = shape != 0 ? 0.5 + 0.5 * outward.y : uv.y;
    color *= 1.0 - under * under * near * near * 0.06;
    fragColor = vec4(mix(plain.rgb, clamp(color, 0.0, 1.0), cover), plain.a);
}
)";
}
