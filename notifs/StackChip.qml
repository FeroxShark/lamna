import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// The chip of a notification stack (NotifCard, NotifEntry): closed, it says how
// many are behind ("+3"); expanded, "Collapse". The change is a `snappy`
// crossfade and the width follows it with a spring. A click flips it (the
// `toggled` signal); the click area is never smaller than Theme.hitTarget,
// even if the pill looks smaller.
//
//     StackChip { extra: 3; expanded: false; onToggled: Notifs.toggleStack(app) }
Pressable {
    id: chip

    // How many are behind the front one.
    property int extra: 0
    property bool expanded: false

    signal toggled()

    readonly property real minWidth: plus.implicitWidth + Theme.space.md * 2
    readonly property real maxWidth: less.implicitWidth + Theme.space.md * 2

    width: Math.round(grow.value)
    height: Theme.space.lg + Theme.space.xs
    radius: height / 2
    padding: 0
    objectName: "notifs.stack"
    onClicked: chip.toggled()

    Spring {
        id: grow
        token: Motion.snappy
        to: chip.expanded ? chip.maxWidth : chip.minWidth
        precision: 0.05
    }
    Spring {
        id: showLess
        token: Motion.snappy
        to: chip.expanded ? 1 : 0
        fade: true
    }

    Rectangle {
        anchors.fill: parent
        radius: chip.radius
        color: Theme.hoverTint
    }
    Text {
        id: plus

        anchors.centerIn: parent
        text: `+${chip.extra}`
        font: Theme.type.caption
        color: Theme.text
        renderType: Theme.textRenderType
        opacity: 1 - showLess.value
    }
    Text {
        id: less

        anchors.centerIn: parent
        text: I18n.tr("Collapse")
        font: Theme.type.caption
        color: Theme.text
        renderType: Theme.textRenderType
        opacity: showLess.value
    }
}
