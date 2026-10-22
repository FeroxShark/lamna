#version 440

// El efecto del cursor al cruzar de un monitor a otro (cursorfx/): una franja
// pegada al borde cruzado, con una línea de luz (costura / membrana, que
// comparten curva: la costura es la membrana sin hundirse) y dos anillos
// chicos (onda). Todo lo mueven resortes de afuera: acá no hay tiempo ni
// loops. Sale premultiplicado y siempre llega a 0 antes del borde del quad
// (una ventana suave al final de la profundidad y del largo), así no se ve el
// rectángulo donde se dibuja, ni con intensidad y tamaño al máximo. Las medidas son tokens `Theme.cursorFx*`.
//
// El quad mide `size` y está centrado en el punto de cruce a lo largo del
// borde: `d` es la distancia al borde de la pantalla (hacia adentro) y `dl`
// la distancia al punto de cruce a lo largo del borde.
//
// Recompilar después de tocarlo:
//     /usr/lib/qt6/bin/qsb --qt6 -o cursorfx/cursor_edge.frag.qsb cursorfx/cursor_edge.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 color;
    // 0 izquierda, 1 derecha, 2 arriba, 3 abajo.
    float edge;
    // La línea: intensidad, profundidad de reposo, cuánto se hunde en el
    // cruce, ancho de la joroba, media largura (reach), grosor, centro blanco, resplandor.
    float lineAmt;
    float inset;
    float dip;
    float sigma;
    float reach;
    float thick;
    float hot;
    float glow;
    // La onda: intensidad, progreso (0..1), radio máximo, el del segundo anillo.
    float waveAmt;
    float waveT;
    float waveR;
    float waveInner;
};

void main() {
    vec2 p = qt_TexCoord0 * size;
    bool vert = edge < 1.5;
    float d = vert ? (edge < 0.5 ? p.x : size.x - p.x) : (edge < 2.5 ? p.y : size.y - p.y);
    float dl = vert ? p.y - size.y * 0.5 : p.x - size.x * 0.5;
    vec4 acc = vec4(0.0);

    if (lineAmt > 0.001) {
        float g = exp(-(dl * dl) / (sigma * sigma));
        float c = max(inset + dip * g, 0.0);
        float slope = dip * g * (-2.0 * dl / (sigma * sigma));
        float dist = abs(d - c) / sqrt(1.0 + slope * slope);
        float t = clamp(1.0 - (dl * dl) / (reach * reach), 0.0, 1.0);
        float env = t * t;
        float core = 1.0 - smoothstep(thick * 0.5 - 0.5, thick * 0.5 + 0.5, dist);
        float halo = exp(-pow(dist / glow, 1.5));
        float a = lineAmt * env * clamp(core + 0.4 * halo, 0.0, 1.0);
        float center = exp(-(dl * dl) / (reach * reach * 0.12));
        vec3 lc = mix(color.rgb, vec3(1.0), hot * center * core);
        acc += vec4(lc * a, a);
    }

    if (waveAmt > 0.001) {
        float r = length(vec2(d, dl));
        float t1 = waveT;
        float t2 = clamp((waveT - 0.12) / 0.88, 0.0, 1.0);
        float r1 = waveR * t1;
        float r2 = waveR * waveInner * t2;
        float ring1 = (1.0 - smoothstep(0.5, 1.5, abs(r - r1))) * (1.0 - t1) * 0.75;
        float ring2 = (1.0 - smoothstep(0.4, 1.3, abs(r - r2))) * (1.0 - t2) * 0.57;
        float s = waveR * 0.4;
        float spot = exp(-(r * r) / (2.0 * s * s)) * 0.22 * (1.0 - t1);
        float a = waveAmt * clamp(ring1 + ring2 + spot, 0.0, 1.0);
        acc += vec4(color.rgb * a, a);
    }

    // Ventana: 1 en el centro, 0 en el borde del quad (hacia adentro y a lo
    // largo del borde). El resplandor ya casi no pesa ahí: esto lo cierra.
    float depth = vert ? size.x : size.y;
    float hl = (vert ? size.y : size.x) * 0.5;
    float win = (1.0 - smoothstep(depth * 0.7, depth, d)) * (1.0 - smoothstep(hl * 0.7, hl, abs(dl)));

    fragColor = clamp(acc, 0.0, 1.0) * win * qt_Opacity;
}
