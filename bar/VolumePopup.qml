import QtQuick
import qs.theme
import qs.ui

// The volume slider of the split pills (Proposal): a small popup hanging from
// the VolumeChip while the mouse is over it or over the popup. It goes up to
// the system maximum (150 %); the part above 100 % is drawn as a warning, as
// in VolumeControl.
//
//     VolumePopup { origin: volume; barData: barData; open: ... }
Popup {
    id: root

    required property ProposalData barData

    // The mouse is over the popup (the owner adds it to the chip's).
    readonly property alias over: hover.hovered

    objectName: "volume"
    edge: Qt.BottomEdge
    material: Theme.material.regular
    radius: Theme.hitTarget / 2 + Theme.space.xs
    padding: Theme.space.sm
    gap: Theme.space.xs

    HoverHandler {
        id: hover
    }
    Slider {
        id: slider

        width: Theme.space.xxl * 5
        height: Theme.hitTarget
        to: root.barData.volumeMax
        warnAbove: root.barData.volumeMax > 1 ? 1 : NaN
        value: root.barData.volume
        fill: Theme.accent
        opacity: root.barData.mute ? Theme.mutedOpacity : 1
        onMoved: v => root.barData.setVolume(v)
    }
}
