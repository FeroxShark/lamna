import QtQuick
import qs.theme

// Una fila de la Configuración: nombre, detalle debajo y, a la derecha, lo
// que se toca (un Interruptor) o un texto de estado.
//
//     Fila { name: "Handy"; detail: "dictado por voz"; Interruptor { ... } }
Item {
    id: root

    property string name
    property string detail
    // Texto a la derecha cuando no hay control (solo lectura).
    property string status
    default property alias trailing: trailingBox.data

    implicitHeight: Theme.hitTarget + Theme.space.xl

    Column {
        anchors.left: parent.left
        anchors.right: trailingBox.left
        anchors.rightMargin: Theme.space.md
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.space.xs / 2

        Text {
            width: parent.width
            text: root.name
            font: Theme.type.body
            color: Theme.text
            renderType: Theme.textRenderType
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: root.detail
            visible: text !== ""
            font: Theme.type.caption
            color: Theme.textMuted
            renderType: Theme.textRenderType
            elide: Text.ElideRight
        }
    }

    Row {
        id: trailingBox

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.space.sm

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.status
            visible: text !== ""
            font: Theme.type.caption
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
    }
}
