import QtQuick
import qs.theme

// El borde rojo de una pantalla (maqueta): un quad con mute_edge.frag, que
// dibuja los tres aspectos según `variant`. `amount` llega ya por resorte.
ShaderEffect {
    id: root

    // 0 marco, 1 niebla, 2 señal.
    property real variant: 0
    property real amount: 0

    readonly property size size: Qt.size(width, height)
    readonly property color color: Theme.critical
    // El fleco frío de la niebla: el azul bajo de la escala de nivel.
    readonly property color cool: Theme.levelLow

    visible: amount > 0.001
    fragmentShader: Qt.resolvedUrl("mute_edge.frag.qsb")
}
