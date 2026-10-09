#version 440

// La rueda de colores de Configuración → Colores: el tono es el ángulo (rojo
// arriba, en el sentido del reloj), la saturación el radio (blanco al
// centro) y `value` el brillo de toda la rueda. Un píxel de anti-aliasing
// en el borde (`edge`, en fracción del radio). Sale premultiplicada, como
// espera el scene graph.
//
// Recompilar después de tocarlo:
//     /usr/lib/qt6/bin/qsb --qt6 -o ui/shaders/hsvwheel.frag.qsb ui/shaders/hsvwheel.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float value;
    float edge;
};

vec3 hsv2rgb(vec3 c) {
    vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
    return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void main() {
    vec2 d = qt_TexCoord0 * 2.0 - 1.0;
    float r = length(d);
    float a = 1.0 - smoothstep(1.0 - edge, 1.0, r);
    float hue = atan(d.x, -d.y) / 6.28318530718;
    vec3 rgb = hsv2rgb(vec3(fract(hue), clamp(r, 0.0, 1.0), value));
    fragColor = vec4(rgb, 1.0) * a * qt_Opacity;
}
