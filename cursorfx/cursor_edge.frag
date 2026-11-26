#version 440

// The cursor effect when crossing from one monitor to another (cursorfx/): a strip
// stuck to the crossed edge, with a line of light (seam / membrane, which
// share a curve: the seam is the membrane without sinking) and two small rings
// (ripple). Springs outside move everything: no time or loops here. It outputs
// premultiplied and always reaches 0 before the quad's edge (a soft window at the
// end of the depth and the length), so the rectangle where it's drawn isn't seen,
// not even at max intensity and size. The measures are `Theme.cursorFx*` tokens.
//
// The quad is `size` and is centered on the crossing point along the edge:
// `d` is the distance to the screen edge (inward) and `dl` the distance to the
// crossing point along the edge.
//
// Recompile after touching it:
//     /usr/lib/qt6/bin/qsb --qt6 -o cursorfx/cursor_edge.frag.qsb cursorfx/cursor_edge.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 color;
    // 0 left, 1 right, 2 top, 3 bottom.
    float edge;
    // The line: intensity, resting depth, how much it sinks at the crossing, width of the bump, half-length (reach), thickness, white center, glow.
    float lineAmt;
    float inset;
    float dip;
    float sigma;
    float reach;
    float thick;
    float hot;
    float glow;
    // The wave: intensity, progress (0..1), max radius, that of the second ring.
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

    // Window: 1 at the center, 0 at the quad's edge (inward and along the edge).
    // The glow barely counts there anymore: this closes it.
    float depth = vert ? size.x : size.y;
    float hl = (vert ? size.y : size.x) * 0.5;
    float win = (1.0 - smoothstep(depth * 0.7, depth, d)) * (1.0 - smoothstep(hl * 0.7, hl, abs(dl)));

    fragColor = clamp(acc, 0.0, 1.0) * win * qt_Opacity;
}
