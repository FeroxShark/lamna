import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Volume: icon, slider and number. It does not store the value: it signals
// with `moved`. If the value changes from outside (the wheel), the thumb
// travels to the new place and the number follows.
//
// Right click anywhere on the control (from the speaker to the number) signals
// with `secondary`: the pill opens the output picker (OutputPicker) there,
// anchored to `sliderItem`. Left click on the speaker signals with `mute`: the
// whole system (the default output) is muted or comes back. With `muted` the
// speaker is crossed out and the slider and number are dimmed
// (Theme.mutedOpacity), by `snappy` spring with fade. `highlight` (0..1) is
// the highlight of the volume OSD (Bar.volumeShown): a tint behind the whole
// control when the volume changes from outside (keyboard, mixer) with the pill
// revealed, and the slider fill goes towards the level color
// (Theme.levelColor). With `max` above 1 (Audio.volumeMax, 150 %) the slider
// reaches there and the part above 100 % is drawn as a warning
// (Slider.warnAbove); the track does not get longer.
//
//     VolumeControl { value: foo.volume; muted: foo.muted; onMoved: v => foo.volume = v; onMute: foo.toggleMuted() }
Item {
    id: root

    // From 0 to `max`.
    property real value: 0
    // How far the slider reaches (1 = 100 %).
    property real max: 1
    // The system is muted.
    property bool muted: false
    // The volume OSD highlight, already by spring.
    property real highlight: 0
    // The slider, to anchor a popup to it.
    readonly property alias sliderItem: slider

    signal moved(real value)
    signal secondary()
    signal mute()

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Spring {
        id: mutedFade
        token: Motion.snappy
        to: root.muted ? 1 : 0
        fade: true
    }
    readonly property real dim: 1 - mutedFade.value * (1 - Theme.mutedOpacity)

    // The highlight: the same air on both sides of the content (from the
    // speaker to the number), not of the box: the speaker has air inside
    // its button and the number reaches the edge (Ferox 2026-10-07: it
    // looked off center).
    Rectangle {
        readonly property real pad: Theme.space.xs

        x: speaker.x + speaker.parent.x - pad
        width: parent.width - x + pad
        height: parent.height
        radius: height / 2
        color: Theme.hoverTint
        opacity: root.highlight
        visible: opacity > 0
    }
    Row {
        id: row

        spacing: Theme.space.xs

        Pressable {
            objectName: "mute"
            width: Theme.hitTarget
            height: Theme.hitTarget
            radius: Theme.hitTarget / 2
            onClicked: root.mute()

            // The two icons crossfade: it never changes abruptly.
            Icon {
                id: speaker
                anchors.centerIn: parent
                name: "volume"
                opacity: 1 - mutedFade.value
            }
            Icon {
                anchors.centerIn: parent
                name: "volumeOff"
                opacity: mutedFade.value
            }
        }
        Slider {
            id: slider

            width: Theme.space.xxl * 3
            to: root.max
            warnAbove: root.max > 1 ? 1 : NaN
            value: root.value
            fill: Theme.mix(Theme.accent, Theme.levelColor(shownValue, mutedFade.value), root.highlight)
            opacity: root.dim
            onMoved: v => root.moved(v)
        }
        Text {
            // Width reserved for the longest number: it does not push the
            // neighbors.
            width: Math.ceil(widest.advanceWidth)
            height: Theme.hitTarget
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            text: Math.round(slider.shownValue * 100)
            font: Theme.type.label
            color: Theme.textMuted
            opacity: root.dim
            renderType: Theme.textRenderType

            TextMetrics {
                id: widest
                font: Theme.type.label
                text: "150"
            }
        }
    }
    // The right button, over the whole control. The speaker Pressable and the
    // slider only take the left one, which passes through this layer
    // untouched.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: root.secondary()
    }
}
