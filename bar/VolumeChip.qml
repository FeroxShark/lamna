import QtQuick
import qs.motion
import qs.theme
import qs.ui

// The compact volume of the split pills (Proposal): the speaker and the value
// ("62"), nothing else. The slider is not here: it shows in a popup
// (VolumePopup) when the mouse stays over it. Click: mutes or restores; the
// wheel steps 5 points up or down. When muted, the speaker is crossed out and
// the number dims (the same Theme.mutedOpacity as VolumeControl).
//
//     VolumeChip { barData: barData }
Pressable {
    id: root

    required property ProposalData barData

    // The mouse is over it (to open the slider popup).
    readonly property alias over: hover.hovered
    readonly property real dim: 1 - mutedFade.value * (1 - Theme.mutedOpacity)
    readonly property real lead: Theme.space.sm

    radius: height / 2
    padding: 0
    implicitHeight: Theme.hitTarget
    implicitWidth: lead + Theme.space.lg + Theme.space.xs + Math.ceil(widest.advanceWidth) + lead
    onClicked: root.barData.toggleMute()

    Spring {
        id: mutedFade
        token: Motion.snappy
        to: root.barData.mute ? 1 : 0
        fade: true
    }
    TextMetrics {
        id: widest
        font: Theme.type.title
        text: "150"
    }
    HoverHandler {
        id: hover
    }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const dir = event.angleDelta.y > 0 ? 1 : -1;
            root.barData.setVolume(Math.max(0, Math.min(root.barData.volumeMax, Math.round((root.barData.volume + dir * 0.05) * 100) / 100)));
        }
    }

    // The two icons crossfade: it never changes abruptly.
    Icon {
        x: root.lead
        y: (root.height - height) / 2
        name: "volume"
        opacity: 1 - mutedFade.value
    }
    Icon {
        x: root.lead
        y: (root.height - height) / 2
        name: "volumeOff"
        opacity: mutedFade.value
    }
    SwapText {
        x: root.lead + Theme.space.lg + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: `${Math.round(root.barData.volume * 100)}`
        font: Theme.type.title
        color: root.barData.volume > 1 ? Theme.warning : Theme.text
        opacity: root.dim
    }
}
