import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Los workspaces como puntos. El activo es una pastilla que viaja de uno a
// otro con un resorte; si se elige otro a mitad de camino, se redirige.
//
//     Workspaces { count: 5; current: algo.ws; onPicked: i => algo.ws = i }
Item {
    id: root

    property int count: 5
    property int current: 0

    signal picked(int index)

    // Cada punto ocupa una zona de click entera.
    readonly property int slot: Theme.hitTarget

    implicitWidth: slot * count
    implicitHeight: slot

    Spring {
        id: pos
        token: Motion.snappy
        to: root.current * root.slot
    }

    Repeater {
        model: root.count

        Pressable {
            required property int index

            x: index * root.slot
            width: root.slot
            height: root.slot
            radius: root.slot / 2
            onClicked: root.picked(index)

            Rectangle {
                anchors.centerIn: parent
                width: Theme.space.sm
                height: width
                radius: width / 2
                color: Theme.textDisabled
            }
        }
    }

    Rectangle {
        readonly property real rest: pos.value + (root.slot - width) / 2

        x: pos.running ? rest : Math.round(rest)
        y: Math.round((root.slot - height) / 2)
        width: Theme.space.lg
        height: Theme.space.sm
        radius: height / 2
        color: Theme.accent
    }
}
