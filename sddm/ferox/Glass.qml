import QtQuick

// El vidrio de ui/Surface.qml con el mismo shader (glass.frag.qsb, que
// instalar.sh copia de vidrio/): tinte, borde interno de luz, contorno,
// brillo de arriba y sombra difusa. Acá no hay blur de Hyprland: va encima
// del fondo que ya viene desenfocado.
Item {
    id: root

    required property ThemeTokens theme
    property color material: theme.materialRegular
    property real radius: height / 2
    property color outline: "transparent"
    property color sheen: "transparent"

    default property alias content: holder.data

    ShaderEffect {
        readonly property real margin: root.theme.shadowMargin
        readonly property size itemSize: Qt.size(width, height)
        readonly property real radius: Math.min(root.radius, root.width / 2, root.height / 2)
        readonly property real edgeWidth: root.theme.edgeWidth
        readonly property real shadowBlur: root.theme.shadowBlur
        readonly property real shadowOffset: root.theme.shadowOffset
        readonly property color tint: root.material
        readonly property color edgeTop: root.theme.edgeTop
        readonly property color edgeBottom: root.theme.edgeBottom
        readonly property color shadowColor: root.theme.shadow
        readonly property color outline: root.outline
        readonly property real outlineWidth: root.outline.a > 0 ? root.theme.outlineWidth : 0
        readonly property color sheen: root.sheen

        x: -margin
        y: -margin
        width: root.width + margin * 2
        height: root.height + margin * 2
        fragmentShader: Qt.resolvedUrl("glass.frag.qsb")
    }

    Item {
        id: holder

        anchors.fill: parent
    }
}
