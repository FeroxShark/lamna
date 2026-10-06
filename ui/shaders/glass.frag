#version 440

// Vidrio de Surface (SMOOTHNESS §6.1) en un solo quad: tinte, grano, borde
// interno de luz y sombra. La sombra se recorta debajo del vidrio para que no
// lo oscurezca: el alfa de adentro es exactamente el del material.
//
// El grano es el esmerilado: ruido fino, estático y por píxel, que se suma al
// tinte. Sale de un hash entero de la posición del píxel dentro del vidrio,
// así que no hay textura que cargar ni nada que cambie entre frames. Solo
// mueve el color, no el alfa: la transparencia del material y el ignore_alpha
// de Hyprland quedan como están. Y como es un sumando propio del vidrio y no
// una mezcla con el fondo, se ve igual sobre un fondo claro que sobre uno
// oscuro.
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
    // Amplitud del grano: cada píxel del vidrio se aclara u oscurece hasta
    // esta fracción de su alfa.
    float grain;
    // Los colores llegan premultiplicados.
    vec4 tint;
    vec4 edgeTop;
    vec4 edgeBottom;
    vec4 shadowColor;
};

// Hash de un píxel, en [0, 1). Determinista: el mismo píxel da siempre el
// mismo valor, por eso el grano es estático. Solo aritmética de float: Qt
// elige la variante GLSL 100 del shader, que no tiene enteros sin signo ni
// desplazamientos de bits.
float hash(vec2 px) {
    vec3 p3 = fract(vec3(floor(px).xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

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

    // Anillo de edgeWidth px pegado al borde, por dentro.
    float ring = cover - clamp(0.5 - d - edgeWidth, 0.0, 1.0);
    float down = clamp((p.y - margin) / (halfGlass.y * 2.0), 0.0, 1.0);
    vec4 edge = mix(edgeTop, edgeBottom, down) * ring;
    // Grano: desplaza el color del tinte en ±grain·alfa, simétrico para no
    // cambiar el promedio. Premultiplicado, el color no puede pasar el alfa.
    float noise = (hash(p) - 0.5) * 2.0 * grain * tint.a;
    vec4 frosted = vec4(clamp(tint.rgb + noise, 0.0, tint.a), tint.a);
    vec4 glass = edge + frosted * cover * (1.0 - edge.a);

    // Sombra: el rectángulo del vidrio achicado y corrido hacia abajo por
    // shadowOffset, así el borde de abajo coincide y arriba casi no asoma.
    vec2 halfShadow = max(halfGlass - shadowOffset, 0.0);
    float ds = roundRect(c - vec2(0.0, shadowOffset), halfShadow, max(radius - shadowOffset, 0.0));
    float soft = 1.0 - smoothstep(-0.5 * shadowBlur, 0.5 * shadowBlur, ds);
    vec4 shadow = shadowColor * soft * (1.0 - cover);

    fragColor = (glass + shadow) * qt_Opacity;
}
