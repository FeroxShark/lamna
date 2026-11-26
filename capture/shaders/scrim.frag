#version 440

// Dimming for the screenshot selector: `scrim` over the whole quad except where
// there is light. Light comes from up to four holes with rounded corners, the same
// as the windows (Hyprland's decoration:rounding):
//
//   travel         the traveling highlight (always on);
//   hole0..hole2  the windows it comes from and goes to, each with its light level
//                  in `lights` (crossfade: the one being left fades out while the
//                  new one lights up, with no edges sweeping the content).
//
// Each hole has a thin soft light border (`edge`, width `edgeSoft`) on its outline,
// weighted by its light level. Inside stays clean.
//
// Recompile after touching it:
//     /usr/lib/qt6/bin/qsb --qt6 -o capture/shaders/scrim.frag.qsb capture/shaders/scrim.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    // Holes in quad pixels: x, y, width, height.
    vec4 travel;
    vec4 hole0;
    vec4 hole1;
    vec4 hole2;
    // Light of hole0, hole1 and hole2 (0 = off, 1 = clean).
    vec4 lights;
    float radius;
    float edgeSoft;
    vec4 scrim;
    vec4 edge;
};

// Signed distance to the outline of the rounded rect (negative inside).
float sdf(vec2 p, vec4 hole) {
    vec2 half_ = hole.zw * 0.5;
    vec2 c = hole.xy + half_;
    float r = min(radius, min(half_.x, half_.y));
    vec2 q = abs(p - c) - (half_ - r);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// (light, border) of a hole with level `l`.
vec2 lit(vec2 p, vec4 hole, float l) {
    if (l <= 0.0 || hole.z <= 0.0 || hole.w <= 0.0)
        return vec2(0.0);
    float d = sdf(p, hole);
    float inside = 1.0 - smoothstep(-0.5, 0.5, d);
    float ring = 1.0 - smoothstep(0.0, edgeSoft, abs(d));
    return vec2(inside, ring) * l;
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 a = lit(p, travel, 1.0);
    a = max(a, lit(p, hole0, lights.x));
    a = max(a, lit(p, hole1, lights.y));
    a = max(a, lit(p, hole2, lights.z));
    // Premultiplied output: dimming where there is no light, plus the border.
    fragColor = (scrim * (1.0 - a.x) + edge * a.y) * qt_Opacity;
}
