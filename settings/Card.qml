import QtQuick
import qs.theme

// A Settings group: title on top (with a note on the right, a count for
// instance) and the rows on a card (Theme.card, md radius), separated by
// Theme.divider (the ListRow with `divider`).
//
//     Card { title: "Applications"; note: "5"; ListRow { ... } ListRow { divider: true; ... } }
Column {
    id: root

    property string title
    property string note
    // The card's inner margin (rows use it as indent).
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
