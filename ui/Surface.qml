import QtQuick
import qs.theme

// Vidrio (SMOOTHNESS §6.1): tinte parejo del material, borde interno de luz
// (más claro arriba, más tenue abajo) y sombra grande y difusa. Sin grano: el
// esmerilado lo pone el blur de Hyprland.
//
//     Surface {
//         material: Theme.material.thick
//         radius: Theme.radius.lg
//         Text { ... }
//     }
//
// El blur no se hace acá: lo pone Hyprland por layerrule del namespace de la
// ventana (CLAUDE.md §8). La sombra sobresale Theme.shadowMargin del item, así
// que la ventana tiene que dejarle ese lugar.
Item {
    id: root

    // Uno de Theme.material: thin, regular, thick u opaque.
    property color material: Theme.material.regular
    property real radius: Theme.radius.lg
    // false para un vidrio apoyado sobre otro: sin sombra.
    property bool elevated: true
    // Cuánto de la sombra se ve (0..1): para apagarla de a poco antes de
    // sacarla con `elevated`.
    property real shadowStrength: 1
    // Contorno del tono contrario al tinte y brillo de arriba (la barra y su
    // aviso de volumen: Theme.outline, Theme.sheen). Transparentes = el
    // vidrio de siempre.
    property color outline: "transparent"
    property color sheen: "transparent"

    default property alias content: holder.data

    ShaderEffect {
        readonly property real margin: root.elevated ? Theme.shadowMargin : 0
        readonly property size itemSize: Qt.size(width, height)
        readonly property real radius: Math.min(root.radius, root.width / 2, root.height / 2)
        readonly property real edgeWidth: Theme.edgeWidth
        readonly property real shadowBlur: Theme.shadowBlur
        readonly property real shadowOffset: Theme.shadowOffset
        readonly property color tint: root.material
        readonly property color edgeTop: Theme.edgeTop
        readonly property color edgeBottom: Theme.edgeBottom
        readonly property color shadowColor: Theme.alpha(Theme.shadow, root.elevated ? Theme.shadow.a * Math.max(0, Math.min(1, root.shadowStrength)) : 0)
        readonly property color outline: root.outline
        readonly property real outlineWidth: root.outline.a > 0 ? Theme.outlineWidth : 0
        readonly property color sheen: root.sheen

        x: -margin
        y: -margin
        width: root.width + margin * 2
        height: root.height + margin * 2
        fragmentShader: Qt.resolvedUrl("shaders/glass.frag.qsb")
    }

    Item {
        id: holder

        anchors.fill: parent
    }
}
