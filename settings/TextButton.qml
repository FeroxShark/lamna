import QtQuick
import qs.theme
import qs.ui

// A text button, with an optional symbol in front (Material Symbols).
// `primary`: filled with the accent (a card's main action).
//
//     TextButton { symbol: "colorize"; label: "Pick from the screen"; onClicked: ... }
Pressable {
    id: root

    property string symbol
    property string label
    property bool primary: false
    property color tone: !enabled ? Theme.textDisabled : primary ? Theme.accentText : Theme.text

    width: content.implicitWidth + Theme.space.lg * 2
    height: Theme.hitTarget + Theme.space.xs
    radius: height / 2
    padding: 0
    opacity: enabled ? 1 : Theme.mutedOpacity

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.primary ? Theme.accent : Theme.tile
    }
    Row {
        id: content

        anchors.centerIn: parent
        spacing: Theme.space.sm

        SymbolIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.symbol
            size: Theme.space.lg + Theme.space.xs
            color: root.tone
            visible: root.symbol !== ""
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
