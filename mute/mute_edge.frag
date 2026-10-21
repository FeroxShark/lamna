#version 440

// Marco rojo de pantalla del overlay de micrófono muteado (mute/): una línea
// fina inset con corchetes gruesos en las esquinas, una marquita en el medio
// de cada borde y un resplandor corto hacia adentro. `amount` (0..1, por
// resorte) es la intensidad general. Sale premultiplicado. Sin loops: no
// depende del tiempo. Las medidas son tokens `Theme.muteFrame*`.
//
// Recompilar después de tocarlo:
//     /usr/lib/qt6/bin/qsb --qt6 -o mute/mute_edge.frag.qsb mute/mute_edge.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    // Llega premultiplicado.
    vec4 color;
    float amount;
    float inset;
    float radius;
    float arm;
    float mark;
    float thick;
    float thin;
    float thinAlpha;
    float glowReach;
    float glowAlpha;
    float cornerBoost;
    float cornerReach;
};

// Distancia con signo a un rectángulo redondeado centrado en el origen.
float roundRect(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float aa(float d) {
    return clamp(0.5 - d, 0.0, 1.0);
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    float dx = min(p.x, size.x - p.x);
    float dy = min(p.y, size.y - p.y);
    float dmin = min(dx, dy);
    bool horizontal = dy < dx;
    // Posición sobre el borde más cercano y largo de ese borde.
    float s = horizontal ? p.x : p.y;
    float len = horizontal ? size.x : size.y;
    float toCorner = min(s, len - s);

    float d = roundRect(p - size * 0.5, size * 0.5 - inset, radius);
    bool bracket = toCorner < arm || abs(s - len * 0.5) < mark;
    float w = bracket ? thick : thin;
    float line = aa(abs(d) - w * 0.5);
    float lineA = bracket ? 1.0 : thinAlpha;
    float glow = exp(-max(dmin - inset, 0.0) / glowReach);
    float boost = 1.0 + cornerBoost * exp(-toCorner / cornerReach);
    float g = glow * boost * glowAlpha;
    vec4 col = color * (line * lineA + g * (1.0 - line * lineA));

    fragColor = col * (amount * qt_Opacity);
}
