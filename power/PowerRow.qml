import QtQuick
import qs.maquetas
import qs.theme
import qs.ui

// Una opción del menú de apagado: ícono y nombre. Las tres filas están
// instanciadas de antemano y no cambian de contenido.
Item {
    id: root

    required property int index
    required property string label
    required property string icon
    property real radius: Theme.radius.md
    property int pad: Theme.space.sm
    property int iconSize: Theme.space.xl

    signal picked(int index)

    Pressable {
        anchors.fill: parent
        objectName: "power." + root.icon
        radius: root.radius
        padding: 0
        onClicked: root.picked(root.index)

        Item {
            anchors.fill: parent

            Icon {
                id: glyph

                name: root.icon
                x: root.pad + Math.round((root.iconSize - width) / 2)
                y: Math.round((parent.height - height) / 2)
            }
            Text {
                x: root.pad + root.iconSize + root.pad
                y: Math.round((parent.height - height) / 2)
                text: root.label
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
                elide: Text.ElideRight
                width: Math.max(0, parent.width - x - root.pad)
            }
        }
    }
}
