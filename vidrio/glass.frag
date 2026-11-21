#version 440

// Vidrio de qs.vidrio/Surface (SMOOTHNESS §6.1) en un solo quad: tinte parejo, borde
// interno de luz y sombra; y, encima, lo líquido (docs/vidrio-liquido.md):
//
// - Refracción: un cliente layer-shell no ve los píxeles de atrás, así que
//   lo que se refracta es el fondo de pantalla (`wall`, la misma imagen que
//   dibuja fondo/, recortada igual) en la posición de pantalla de cada
//   fragmento (`screenOrigin` + `screenScale`). El corrimiento va por la
//   normal del rectángulo redondeado, fuerte en el borde y nulo pasando
//   `bezel`. Sobre una ventana no sirve (el fondo no es lo de atrás):
//   Surface baja `lensMix` a 0 y queda el vidrio de siempre sobre el blur
//   de Hyprland.
// - Aberración: R y B se corren distinto que G, solo donde hay corrimiento.
// - Brillo especular: una línea pegada al borde (y un halo hacia adentro)
//   donde la normal mira a la luz (`lightPos`, en px del quad), más un
//   reflejo más tenue del lado contrario. Anda con o sin refracción.
//
// Todo depende de uniforms: el quad se redibuja solo cuando algo cambia
// (posición, tamaño, cursor encima), nunca en loop. La sombra se recorta debajo del vidrio para que no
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
//     /usr/lib/qt6/bin/qsb --qt6 -o vidrio/glass.frag.qsb vidrio/glass.frag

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
    // Lo líquido. lensMix 0..1: cuánto del fondo refractado (0 = sin
    // textura, el vidrio de siempre).
    float lensMix;
    // 1 = el fondo se mueve (video): refracta solo la banda del borde.
    float rimOnly;
    float lensRefraction;
    float bezel;
    float aberration;
    float frost;
    // Aumento del centro (1 = nada).
    float zoom;
    float specular;
    float shininess;
    float specularWidth;
    // Píxel (0,0) del quad en coordenadas del monitor, y cuántos px de
    // monitor mide un px del quad (Surface dentro de algo escalado).
    vec2 screenOrigin;
    float screenScale;
    vec2 screenSize;
    // Tamaño de la imagen del fondo (para recortarla como PreserveAspectCrop).
    vec2 wallSize;
    // La luz, en px del quad.
    vec2 lightPos;
};

layout(binding = 1) uniform sampler2D wall;

// Distancia con signo a un rectángulo redondeado centrado en el origen.
float roundRect(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// Normal hacia afuera del rectángulo redondeado (gradiente de roundRect).
vec2 roundRectNormal(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    vec2 s = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
    if (q.x > 0.0 && q.y > 0.0)
        return s * normalize(q);
    return q.x > q.y ? vec2(s.x, 0.0) : vec2(0.0, s.y);
}

// El fondo en un punto del monitor (px), recortado como PreserveAspectCrop.
vec3 wallAt(vec2 sp, float bias) {
    float k = max(screenSize.x / wallSize.x, screenSize.y / wallSize.y);
    vec2 uv = ((sp - screenSize * 0.5) / k + wallSize * 0.5) / wallSize;
    // Fuera del monitor (la lente de un vidrio pegado al borde mira más
    // allá), espejado: recortar repetía la última fila en manchas.
    uv = 1.0 - abs(1.0 - abs(uv));
    return texture(wall, uv, bias).rgb;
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

    // Lente: 0 en el borde, 1 pasando `bezel` hacia adentro.
    float depth = clamp(-d / max(bezel, 1.0), 0.0, 1.0);
    float rim = 1.0 - depth;
    // La normal sale de un rectángulo con el radio llevado al ancho de la
    // lente: así es continua también donde el radio real es más chico que
    // `bezel` (sin quiebres en la diagonal de las esquinas, que se veían
    // como rayas).
    float rn = min(max(radius, bezel), min(halfGlass.x, halfGlass.y));
    vec2 n = roundRectNormal(c, halfGlass, rn);

    vec4 base = tint;
    if (lensMix > 0.0) {
        // Perfil de la lente: corrimiento máximo en el borde que baja suave
        // (derivada 0 al terminar la curva). Se muestrea hacia AFUERA: el
        // borde junta el fondo que rodea al vidrio y lo dobla hacia adentro
        // (comprime, nunca estira: sin manchas), y el centro aumenta un poco
        // como una lupa (`zoom`).
        float prof = rim * rim * (3.0 - 2.0 * rim);
        prof = prof * prof;
        float mag = lensRefraction * prof;
        vec2 sp = screenOrigin + (itemSize * 0.5 + c / zoom) * screenScale;
        vec2 off = n * mag * screenScale;
        // El mismo esmerilado en todo el vidrio: la curva se lee por la
        // forma, no por el ruido. Donde la lente comprime, texture() ya baja
        // de mipmap por las derivadas (sin aliasing).
        float bias = frost;
        vec3 bg = vec3(0.0);
        // Cuatro taps en cruz girada a medio píxel: sin serrucho donde la
        // lente comprime.
        for (int i = 0; i < 4; i++) {
            vec2 j = vec2(i < 2 ? 0.5 : -0.5, (i == 0 || i == 2) ? 0.25 : -0.25) * screenScale;
            j = vec2(j.x + j.y, j.y - j.x) * 0.5;
            bg.r += wallAt(sp + j + off * (1.0 + aberration), bias).r;
            bg.g += wallAt(sp + j + off, bias).g;
            bg.b += wallAt(sp + j + off * (1.0 - aberration), bias).b;
        }
        bg *= 0.25;
        // El fondo va opaco debajo del tinte: tapa el blur de Hyprland.
        vec4 clear = vec4(tint.rgb + bg * (1.0 - tint.a), 1.0);
        float w = lensMix * mix(1.0, smoothstep(0.0, 0.6, rim), rimOnly);
        base = mix(tint, clear, w);
    }
    vec4 body = (lit + base * (1.0 - lit.a)) * cover;
    vec4 glass = edge + body * (1.0 - edge.a);

    // Brillo: la luz vista desde este punto del borde y desde el centro.
    if (specular > 0.0) {
        vec2 toLight = lightPos - p;
        vec2 L = normalize(mix(toLight, lightPos - itemSize * 0.5, 0.5) + vec2(0.0, -1e-3));
        float facing = max(dot(n, L), 0.0);
        float back = max(dot(n, -L), 0.0);
        float lobe = pow(facing, shininess) + 0.4 * pow(back, shininess);
        // Línea pegada al borde (llena hasta specularWidth, después cae) y
        // un halo que entra con la curva de la lente.
        float line = 1.0 - smoothstep(specularWidth * 0.5, specularWidth * 1.5, -d);
        // Halo y Fresnel (brillo parejo en la curva) solo con lente: sin
        // fondo refractado, sobre una ventana, quedaban como manchas en las
        // esquinas de adentro. Ahí queda solo la línea del borde.
        float halo = rim * rim * rim * 0.6 * lensMix;
        float fresnel = rim * rim * rim * rim * 0.18 * lensMix;
        float a = clamp(specular * (lobe * (line + halo) + fresnel), 0.0, 0.95) * cover;
        glass = vec4(a) + glass * (1.0 - a);
    }

    // Sombra: el rectángulo del vidrio achicado y corrido hacia abajo por
    // shadowOffset, así el borde de abajo coincide y arriba casi no asoma.
    vec2 halfShadow = max(halfGlass - shadowOffset, 0.0);
    float ds = roundRect(c - vec2(0.0, shadowOffset), halfShadow, max(radius - shadowOffset, 0.0));
    float soft = 1.0 - smoothstep(-0.5 * shadowBlur, 0.5 * shadowBlur, ds);
    vec4 shadow = shadowColor * soft * (1.0 - cover);

    fragColor = (glass + shadow) * qt_Opacity;
}
