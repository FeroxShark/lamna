import QtQuick
import qs.theme

// Un grupo de la Configuración: título arriba (con una nota a la derecha,
// un conteo por ejemplo) y las filas sobre una tarjeta (Theme.card, radio
// md), separadas por Theme.divider (la Fila con `divider`).
//
//     Tarjeta { title: "Aplicaciones"; note: "5"; Fila { ... } Fila { divider: true; ... } }
Column {
    id: root

    property string title
    property string note
    // Margen de adentro de la tarjeta (las filas lo usan de sangría).
    property int inset: 0
    default property alias rows: list.data

    spacing: Theme.space.sm

    Item {
        width: root.width
        height: heading.implicitHeight
        visible: root.title !== ""

        Text {
            id: heading

            x: Theme.space.xs
            text: root.title
            font: Theme.type.label
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: Theme.space.xs
            text: root.note
            font: Theme.type.caption
            color: Theme.textDisabled
            renderType: Theme.textRenderType
        }
    }

    Rectangle {
        width: root.width
        height: list.implicitHeight + root.inset * 2
        radius: Theme.radius.md
        color: Theme.card

        Column {
            id: list

            x: root.inset
            y: root.inset
            width: parent.width - root.inset * 2
        }
    }
}
