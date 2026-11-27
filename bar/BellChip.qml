import QtQuick
import qs.motion
import qs.theme
import qs.ui

// The bell with the count of the split pills (Proposal): with unread ones, the
// bell goes in the accent with the number beside it; with none, a quiet gray
// bell; with do not disturb, crossed out. Click: the notifications panel.
//
//     BellChip { barData: barData; onClicked: panel.toggle() }
Pressable {
    id: root

    required property ProposalData barData
    property bool panelOpen: false

    readonly property int count: barData.unread
    readonly property real lead: Theme.space.sm
    readonly property real countW: count > 0 ? Math.ceil(countM.advanceWidth) + Theme.space.xs : 0

    radius: height / 2
    padding: 0
    implicitHeight: Theme.hitTarget
    implicitWidth: Math.max(Theme.hitTarget, lead + Theme.space.lg + countW + lead)

    Spring {
        id: unread
        token: root.count > 0 ? Motion.smooth : Motion.smoothExit
        to: root.count > 0 ? 1 : 0
        fade: true
    }
    Spring {
        id: dnd
        token: Motion.snappy
        to: root.barData.quiet ? 1 : 0
        fade: true
    }
    TextMetrics {
        id: countM
        font: Theme.type.labelStrong
        text: "0".repeat(String(Math.max(1, root.count)).length)
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.activeFill
        opacity: root.panelOpen ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Motion.scaled(120)
            }
        }
    }

    // The icon centered if there is no number; shifted left if there is one.
    readonly property real iconX: Math.round((width - countW - Theme.space.lg) / 2)
    Repeater {
        model: [
            { name: "bell", accent: false },
            { name: "bell", accent: true },
            { name: "bellOff", accent: false },
            { name: "bellOff", accent: true }
        ]

        Icon {
            required property var modelData

            x: root.iconX
            y: (root.height - height) / 2
            name: modelData.name
            color: modelData.accent ? Theme.accent : Theme.text
            opacity: (name === "bellOff" ? dnd.value : 1 - dnd.value) * (modelData.accent ? unread.value : 1 - unread.value)
        }
    }
    SwapText {
        x: root.iconX + Theme.space.lg + Theme.space.xs - 2
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: String(Math.max(1, root.count))
        font: Theme.type.labelStrong
        color: Theme.accent
        opacity: unread.value
    }
}
