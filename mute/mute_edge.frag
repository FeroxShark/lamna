#version 440

// Borde de pantalla del overlay de micrófono muteado (maqueta, mute/). Tres
// aspectos de la misma pieza, elegidos con `variant`:
//   0 marco:  línea fina inset con corchetes en las esquinas y un resplandor
//             corto pegado al borde.
//   1 niebla: velo rojo ancho que se espesa en las esquinas, con scanlines y
//             un fleco frío (`cool`) detrás del rojo.
//   2 señal:  tacos de longitud irregular que crecen desde el borde, riel
//             fino y esquinas cortadas en diagonal.
// `amount` (0..1, por resorte) es la intensidad general. Sale premultiplicado.
// Sin loops: no depende del tiempo.
//
// Recompilar después de tocarlo:
//     /usr/lib/qt6/bin/qsb --qt6 -o mute/mute_edge.frag.qsb mute/mute_edge.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    // Llegan premultiplicados.
    vec4 color;
    vec4 cool;
    float amount;
    float variant;
};

float hash(float n) {
    return fract(sin(n * 12.9898) * 43758.5453);
}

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

    vec4 col = vec4(0.0);

    if (variant < 0.5) {
        float inset = 10.0;
        vec2 c = p - size * 0.5;
        float d = roundRect(c, size * 0.5 - inset, 14.0);
        // Corchetes gruesos hasta `arm` de cada esquina, más una marquita
        // en el medio de cada borde; el resto es una línea de 1 px.
        float arm = 96.0;
        bool bracket = toCorner < arm || abs(s - len * 0.5) < 22.0;
        float w = bracket ? 2.5 : 1.0;
        float line = aa(abs(d) - w * 0.5);
        float lineA = bracket ? 1.0 : 0.38;
        // Resplandor corto hacia adentro del marco.
        float glow = exp(-max(dmin - inset, 0.0) / 34.0);
        float cornerBoost = 1.0 + 0.9 * exp(-toCorner / 120.0);
        float g = glow * cornerBoost * 0.42;
        col = color * (line * lineA + g * (1.0 - line * lineA));
    } else if (variant < 1.5) {
        float reach = 150.0;
        float g = exp(-dx / reach) + exp(-dy / reach);
        g = pow(clamp(g * 0.62, 0.0, 1.4), 1.35);
        // Scanlines de 3 px que solo se notan donde hay velo.
        float scan = 0.82 + 0.18 * step(0.5, fract(p.y / 3.0));
        // Fleco frío: un anillo angosto más adentro que el rojo.
        float ring = exp(-pow((dmin - 46.0) / 20.0, 2.0));
        float cornerRing = ring * (0.45 + 0.55 * exp(-toCorner / 260.0));
        vec4 red = color * (g * scan * 0.78);
        vec4 fringe = cool * (cornerRing * 0.32);
        col = red + fringe * (1.0 - red.a);
    } else {
        // Tacos: celdas de 12 px sobre el borde, 3 de ancho, de largo
        // aleatorio, más largos cerca de las esquinas.
        float cell = floor(s / 12.0);
        float edgeId = horizontal ? (p.y < size.y * 0.5 ? 0.0 : 1.0) : (p.x < size.x * 0.5 ? 2.0 : 3.0);
        float h = hash(cell + edgeId * 211.0);
        float boost = 1.0 + 1.4 * exp(-toCorner / 260.0);
        float tlen = (3.0 + 30.0 * h * h) * boost * amount;
        float inCell = step(fract(s / 12.0) * 12.0, 3.0);
        float tick = inCell * aa(dmin - tlen) * (1.0 - 0.55 * clamp(dmin / max(tlen, 1.0), 0.0, 1.0));
        float rail = aa(abs(dmin - 1.5) - 0.75);
        // Esquinas cortadas: triángulo lleno con contorno de 1 px.
        float chamfer = 58.0;
        float cd = (dx + dy - chamfer) * 0.7071;
        float fill = aa(cd) * 0.55;
        float outline = aa(abs(cd) - 0.6);
        float glow = exp(-dmin / 36.0) * 0.16;
        float a = max(max(tick, rail * 0.7), max(fill, outline));
        col = color * (a + glow * (1.0 - a));
    }

    fragColor = col * (amount * qt_Opacity);
}
