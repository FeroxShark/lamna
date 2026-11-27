import QtQuick
import qs.theme
import qs.services as Services

// Volume and power. The volume is the real one (services/Audio): the slider
// requests it and the value comes back from the node. The power button
// signals with `power`: the pill hosting it opens the menu right there
// (qs.power). A right click on the volume control signals with `outputs`: the
// pill opens the output picker. Clicking the speaker mutes or restores the
// system.
Row {
    id: root

    // The volume slider, to anchor the output picker to it.
    readonly property alias slider: volume.sliderItem
    // The highlight of the volume OSD (see VolumeControl).
    property real volumeHighlight: 0

    // What is shown (Settings, Services.Settings). With none of them, the
    // row takes no space and the pill makes no room for it.
    property bool showVolume: true
    property bool showPower: true

    signal power()
    signal outputs()

    spacing: Theme.space.xs

    VolumeControl {
        id: volume

        visible: root.showVolume
        value: Services.Audio.volume
        max: Services.Audio.volumeMax
        muted: Services.Audio.muted
        highlight: root.volumeHighlight
        onMoved: value => Services.Audio.setVolume(value)
        onSecondary: root.outputs()
        onMute: Services.Audio.toggleMuted()
    }
    IconButton {
        icon: "power"
        visible: root.showPower
        objectName: "power"
        onClicked: root.power()
    }
}
