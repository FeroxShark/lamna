#version 440

// Oscurecido del selector de capturas: `scrim` en todo el quad menos donde
// hay luz. La luz la dan hasta cuatro huecos con las esquinas redondeadas
// igual que las ventanas (decoration:rounding de Hyprland):
//
//   mover          el realce que viaja (siempre prendido);
//   hole0..hole2   las ventanas de donde viene y adonde va, cada una con su
//                  nivel de luz en `lights` (crossfade: la que se deja se
//                  apaga mientras la nueva se prende, sin bordes que barran
//                  el contenido).
//
// Cada hueco lleva un borde fino y suave de luz (`edge`, de ancho `edgeSoft`)
// sobre su contorno, pesado por su nivel de luz. Adentro queda limpio.
//
// Recompilar después de tocarlo:
//     /usr/lib/qt6/bin/qsb --qt6 -o captura/shaders/scrim.frag.qsb captura/shaders/scrim.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    // Huecos en píxeles del quad: x, y, ancho, alto.
    vec4 mover;
    vec4 hole0;
    vec4 hole1;
    vec4 hole2;
    // Luz de hole0, hole1 y hole2 (0 = apagado, 1 = limpio).
    vec4 lights;
    float radius;
    float edgeSoft;
    vec4 scrim;
    vec4 edge;
};

// Distancia con signo al contorno del rect redondeado (negativa adentro).
float sdf(vec2 p, vec4 hole) {
    vec2 half_ = hole.zw * 0.5;
    vec2 c = hole.xy + half_;
    float r = min(radius, min(half_.x, half_.y));
    vec2 q = abs(p - c) - (half_ - r);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// (luz, borde) de un hueco con nivel `l`.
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
    vec2 a = lit(p, mover, 1.0);
    a = max(a, lit(p, hole0, lights.x));
    a = max(a, lit(p, hole1, lights.y));
    a = max(a, lit(p, hole2, lights.z));
    // Salida premultiplicada: oscurecido donde no hay luz, más el borde.
    fragColor = (scrim * (1.0 - a.x) + edge * a.y) * qt_Opacity;
}
