// i18n: no
import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Button for the debug tools: a Pressable with a background. `selected` paints
// it with the accent, for a chosen option or a toggle that is on.
Pressable {
    id: chip

    property string label
    property string caption: ""
    property bool selected: false

    implicitWidth: Math.max(Theme.hitTarget, texts.width + Theme.space.md * 2)
    implicitHeight: Math.max(Theme.hitTarget, texts.height + Theme.space.sm * 2)

    Spring {
        id: pick
        token: chip.selected ? Motion.snappy : Motion.snappyExit
        to: chip.selected ? 1 : 0
        fade: true
    }

    Rectangle {
        anchors.fill: parent
        radius: chip.radius
        color: Theme.hoverTint
    }
    Rectangle {
        anchors.fill: parent
        radius: chip.radius
        color: Theme.accent
        opacity: Math.max(0, Math.min(1, pick.value))
    }
    Column {
        id: texts

        anchors.centerIn: parent

        Ink {
            anchors.horizontalCenter: parent.horizontalCenter
            text: chip.label
            mix: pick.value
        }
        Ink {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: chip.caption !== ""
            text: chip.caption
            font: Theme.type.caption
            color: Theme.textMuted
            mix: pick.value
        }
    }
}
