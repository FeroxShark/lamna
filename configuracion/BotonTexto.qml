import QtQuick
import qs.theme
import qs.ui
import qs.maquetas

// Un botón de texto, con un ícono opcional adelante.
//
//     BotonTexto { icon: "picker"; label: "Elegir de la pantalla"; onClicked: ... }
Pressable {
    id: root

    property string icon
    property string label
    property color tone: enabled ? Theme.text : Theme.textDisabled

    width: content.implicitWidth + Theme.space.md * 2
    height: Theme.hitTarget
    radius: height / 2
    padding: 0

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.hoverTint
    }
    Row {
        id: content

        anchors.centerIn: parent
        spacing: Theme.space.sm

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            color: root.tone
            visible: root.icon !== ""
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font: Theme.type.label
            color: root.tone
            renderType: Theme.textRenderType
        }
    }
}
