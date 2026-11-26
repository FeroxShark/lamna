#version 440

// Lupa de vidrio líquido para el visor de fotos (visor/Lupa.qml).
//
// Esfera de vidrio redonda que muestrea la escena de la foto debajo (`photoTex`)
// con aumento `mag` en el centro (1,3 a 4, defecto 1,8) y una lente convexa más
// fuerte hacia el borde: las líneas rectas se curvan siguiendo el menisco.
// En el borde lleva aberración cromática radial (flecos rojo/azul finos),
// brillo especular arriba (con contrarreflejo suave abajo), Fresnel, anillo de
// luz interno y sombra suave proyectada afuera (sin oscurecer el vidrio).
//
// Recompilar después de tocarlo:
//     /usr/lib/qt6/bin/qsb --qt6 -o visor/shaders/lupa.frag.qsb visor/shaders/lupa.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Tamaño del quad en px: diámetro de la esfera + 2 * margin para la sombra.
    vec2 itemSize;
    float margin;
    // Tamaño de la escena capturada (`photoTex`) en px.
    vec2 stageSize;
    // Centro de la lupa en coordenadas de la escena (px).
    vec2 center;
    // Aumento en el centro (1,3 a 4,0).
    float mag;
    // Intensidad de la aberración cromática en el borde.
    float aberration;
    // Intensidad del brillo especular (0 a 1).
    float specular;
    // Fondo detrás de la foto (`Theme.surface`, premultiplicado).
    vec4 bgColor;
    // Borde interno de luz (`Theme.edgeTop` y `Theme.edgeBottom`, premultiplicados).
    vec4 edgeTop;
    vec4 edgeBottom;
    float edgeWidth;
    // Sombra suave (`Theme.shadow*`, color premultiplicado).
    vec4 shadowColor;
    float shadowBlur;
    float shadowOffset;
};

layout(binding = 1) uniform sampler2D photoTex;

vec3 sampleStage(vec2 sp) {
    vec2 uv = sp/max(stageSize, vec2(1.0));
    vec2 clamped = clamp(uv, vec2(0.0), vec2(1.0));
    vec3 col = texture(photoTex, clamped).rgb;
    float inX = smoothstep(-0.5, 0.5, sp.x) * (1.0 - smoothstep(stageSize.x - 0.5, stageSize.x + 0.5, sp.x));
    float inY = smoothstep(-0.5, 0.5, sp.y) * (1.0 - smoothstep(stageSize.y - 0.5, stageSize.y + 0.5, sp.y));
    return mix(bgColor.rgb, col, inX * inY);
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 c = p - itemSize * 0.5;
    float radius = min(itemSize.x, itemSize.y) * 0.5 - margin;
    float dist = length(c);
    float d = dist - radius;
    float cover = clamp(0.5 - d, 0.0, 1.0);

    vec4 glass = vec4(0.0);
    if (cover > 0.0) {
        float invR = 1.0/max(radius, 1.0);
        float r = clamp(dist * invR, 0.0, 1.0);
        vec2 u = c * invR;
        vec2 n2 = dist > 1e-4 ? c/dist : vec2(0.0, -1.0);

        // Perfil óptico de la esfera: centro nítido con aumento `mag` y curvatura
        // suave que se acentúa hacia el menisco del borde. Al muestrear más
        // afuera cerca del borde (`s` crece con `r`), el borde comprime y curva
        // el contenido hacia adentro sin estirar ni manchar.
        float r2 = r * r;
        float r4 = r2 * r2;
        float curve = 0.12 * r2 + 0.88 * r4 * sqrt(r);
        float baseScale = 1.0/max(mag, 1.0);
        float zoomT = clamp((mag - 1.3)/2.7, 0.0, 1.0);
        float delta = mix(0.52, 0.72, zoomT);
        float bend = delta * curve;

        // Aberración cromática radial: nula en el centro, flecos rojo/azul
        // finos donde la lente dobla más el rayo cerca del borde.
        float disp = bend * smoothstep(0.28, 1.0, r) * aberration;
        float sR = baseScale + bend - disp;
        float sG = baseScale + bend;
        float sB = baseScale + bend + disp;

        // Cuatro muestras en cruz girada a medio píxel: evita serrucho y moiré
        // en la banda comprimida del borde.
        vec3 refr = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec2 j = vec2(i < 2 ? 0.5 : -0.5, (i == 0 || i == 2) ? 0.25 : -0.25);
            j = vec2(j.x + j.y, j.y - j.x) * 0.5;
            vec2 cj = c + j;
            refr.r += sampleStage(center + cj * sR).r;
            refr.g += sampleStage(center + cj * sG).g;
            refr.b += sampleStage(center + cj * sB).b;
        }
        refr *= 0.25;

        // Normal 3D de la cúpula para reflejo especular y Fresnel.
        float z = sqrt(max(0.001, 1.0 - r2));
        vec3 N = normalize(vec3(u, z * 1.15));
        vec3 V = vec3(0.0, 0.0, 1.0);
        vec3 L = normalize(vec3(-0.18, -0.78, 0.60));
        vec3 H = normalize(L + V);

        // Brillo especular arriba: reflejo suave en la cúpula + arco nítido
        // pegado al borde superior, más un contrarreflejo cáustico tenue abajo.
        float domeSpec = pow(max(dot(N, H), 0.0), 26.0) * 0.24;
        vec2 L2 = normalize(vec2(-0.18, -0.98));
        float topArc = pow(max(dot(n2, L2), 0.0), 4.0);
        float botArc = pow(max(dot(n2, -L2), 0.0), 5.0);
        float rimLine = 1.0 - smoothstep(1.2, 3.4, -d);
        float rimHalo = r4 * r2 * 0.48;
        float primarySpec = topArc * (rimLine * 0.78 + rimHalo * 0.52) + domeSpec;
        float secondarySpec = botArc * (rimLine * 0.28 + r4 * r4 * 0.16);
        float fresnel = pow(1.0 - max(dot(N, V), 0.0), 3.2);

        // Volumen sutil de vidrio grueso en el borde (sin apagar la foto).
        vec3 col = refr * (1.0 - 0.04 * r4);
        float specA = clamp(specular * (primarySpec + secondarySpec + fresnel * 0.12), 0.0, 0.90);
        col = col * (1.0 - specA) + vec3(specA);

        // Anillo interno de luz (edgeTop -> edgeBottom) y trazo exterior muy
        // fino para que el borde se lea también sobre fotos blancas.
        float ring = cover - clamp(0.5 - d - edgeWidth, 0.0, 1.0);
        float down = clamp(0.5 + u.y * 0.5, 0.0, 1.0);
        vec4 edge = mix(edgeTop, edgeBottom, down) * ring;
        col = edge.rgb + col * (1.0 - edge.a);

        float outerLine = cover - clamp(0.5 - d - 1.0, 0.0, 1.0);
        col = mix(col, col * 0.70, outerLine * 0.35);

        glass = vec4(col * cover, cover);
    }

    // Sombra suave debajo de la esfera, recortada fuera del vidrio.
    vec2 sc = c - vec2(0.0, shadowOffset * 1.25);
    float ds = length(sc) - max(radius - shadowOffset * 0.25, 0.0);
    float soft = 1.0 - smoothstep(-shadowBlur * 0.45, shadowBlur * 0.70, ds);
    soft = soft * soft;
    // Sombra de contacto corta cerca del borde inferior para despegar la esfera.
    float contact = 1.0 - smoothstep(-shadowBlur * 0.12, shadowBlur * 0.28, ds);
    float shadowMask = clamp(soft * 0.82 + contact * 0.28, 0.0, 1.0);
    vec4 shadow = shadowColor * shadowMask * (1.0 - cover);

    fragColor = (glass + shadow) * qt_Opacity;
}
