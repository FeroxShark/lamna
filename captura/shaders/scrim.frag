#version 440

// Oscurecido del selector de capturas: pinta `scrim` en todo el quad menos
// adentro del realce, un rectángulo con las esquinas redondeadas igual que
// las ventanas (decoration:rounding de Hyprland). Adentro queda limpio. Un
// borde de 1 px con antialiasing, nada más: ni marco ni capa encima.
//
// Recompilar después de tocarlo:
//     /usr/lib/qt6/bin/qsb --qt6 -o captura/shaders/scrim.frag.qsb captura/shaders/scrim.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    // El realce en píxeles del quad: x, y, ancho, alto.
    vec4 hole;
    float radius;
    vec4 scrim;
};

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 half_ = hole.zw * 0.5;
    vec2 c = hole.xy + half_;
    float r = min(radius, min(half_.x, half_.y));
    vec2 q = abs(p - c) - (half_ - r);
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    // d < 0 adentro del realce. smoothstep sobre 1 px para el borde.
    float outside = smoothstep(-0.5, 0.5, d);
    fragColor = scrim * (outside * qt_Opacity);
}
