#version 440

// Vidrio de Surface (SMOOTHNESS §6.1) en un solo quad: tinte parejo, borde
// interno de luz y sombra. La sombra se recorta debajo del vidrio para que no
// lo oscurezca: el alfa de adentro es exactamente el del material.
//
// Sin grano: Ferox lo sacó (2026-10-06) porque ensuciaba el vidrio; el
// esmerilado lo pone el blur de Hyprland, y el tinte queda liso.
//
// El borde del vidrio lleva un píxel de anti-aliasing (`cover`), que es una
// rampa de alfa de 0 al alfa del material. Ojo: el `ignore_alpha` de la
// layerrule de Hyprland corta el blur por alfa, así que los píxeles de la
// rampa que quedan por debajo se componen sobre el fondo sin desenfocar y el
// borde se ve con serrucho. Cuanto más bajo ese umbral respecto del material
// más fino, más suave el borde (CLAUDE.md §8).
//
// Recompilar después de tocarlo:
//     /usr/lib/qt6/bin/qsb --qt6 -o ui/shaders/glass.frag.qsb ui/shaders/glass.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Tamaño del quad: el vidrio más `margin` por lado para la sombra.
    vec2 itemSize;
    float margin;
    float radius;
    float edgeWidth;
    float shadowBlur;
    float shadowOffset;
    // Los colores llegan premultiplicados.
    vec4 tint;
    vec4 edgeTop;
    vec4 edgeBottom;
    vec4 shadowColor;
    // Contorno del tono contrario al tinte, en el borde de afuera (0 de
    // ancho = sin contorno: el borde de luz queda pegado al borde).
    vec4 outline;
    float outlineWidth;
    // Brillo de arriba que se apaga hacia abajo (transparente = tinte liso).
    vec4 sheen;
};

// Distancia con signo a un rectángulo redondeado centrado en el origen.
float roundRect(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 c = p - itemSize * 0.5;
    vec2 halfGlass = itemSize * 0.5 - margin;

    float d = roundRect(c, halfGlass, radius);
    float cover = clamp(0.5 - d, 0.0, 1.0);

    // Contorno de outlineWidth px pegado al borde y, por dentro de él, el
    // anillo de luz de edgeWidth px.
    float inside = clamp(0.5 - d - outlineWidth, 0.0, 1.0);
    float outer = cover - inside;
    float ring = inside - clamp(0.5 - d - outlineWidth - edgeWidth, 0.0, 1.0);
    float down = clamp((p.y - margin) / (halfGlass.y * 2.0), 0.0, 1.0);
    vec4 edge = mix(edgeTop, edgeBottom, down) * ring + outline * outer;
    // El brillo se apaga en curva: arriba se nota, a la mitad ya casi no.
    vec4 lit = sheen * (1.0 - down) * (1.0 - down);
    vec4 body = (lit + tint * (1.0 - lit.a)) * cover;
    vec4 glass = edge + body * (1.0 - edge.a);

    // Sombra: el rectángulo del vidrio achicado y corrido hacia abajo por
    // shadowOffset, así el borde de abajo coincide y arriba casi no asoma.
    vec2 halfShadow = max(halfGlass - shadowOffset, 0.0);
    float ds = roundRect(c - vec2(0.0, shadowOffset), halfShadow, max(radius - shadowOffset, 0.0));
    float soft = 1.0 - smoothstep(-0.5 * shadowBlur, 0.5 * shadowBlur, ds);
    vec4 shadow = shadowColor * soft * (1.0 - cover);

    fragColor = (glass + shadow) * qt_Opacity;
}
