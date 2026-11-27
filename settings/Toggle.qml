import QtQuick
import qs.motion
import qs.theme
import qs.ui

// A yes/no toggle. It doesn't keep the state: it emits `toggled` and the owner
// writes it (the change is optimistic in the service).
//
//     Toggle { checked: thing.on; onToggled: on => thing.set(on) }
//
// The knob travels with `snappy` and the track fills with the accent in a
// crossfade: interrupted halfway, it comes back from where it is.
Pressable {
    id: root

    property bool checked: false
    signal toggled(bool on)

    readonly property int trackW: Theme.space.xxl + Theme.space.sm
    readonly property int trackH: Theme.space.xl
    readonly property int knob: trackH - Theme.space.xs * 2

    width: trackW
    height: trackH
    radius: trackH / 2
    padding: 0
    onClicked: toggled(!checked)

    Spring {
        id: on
        token: Motion.snappy
        to: root.checked ? 1 : 0
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.track
    }
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.accent
        opacity: Math.max(0, Math.min(1, on.value))
    }
    // The knob: white on the off track, the text color on the on accent; the two
    // colors crossfade.
    Item {
        x: Theme.space.xs + (root.trackW - root.knob - Theme.space.xs * 2) * on.value
        y: Theme.space.xs
        width: root.knob
        height: root.knob

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.text
            opacity: 1 - Math.max(0, Math.min(1, on.value))
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.accentText
            opacity: Math.max(0, Math.min(1, on.value))
        }
    }
}
