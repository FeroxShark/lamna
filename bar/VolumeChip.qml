import QtQuick
import qs.motion
import qs.theme
import qs.ui

// El volumen compacto de las pastillas divididas (Propuesta): el parlante y el
// valor ("62"), nada más. El slider no está acá: aparece en un popup
// (VolumenPopup) cuando el mouse se queda encima. Click: silencia o devuelve;
// la ruedita sube y baja de a 5 puntos. Con mute, el parlante se tacha y el
// número se apaga (el mismo Theme.mutedOpacity que VolumeControl).
//
//     VolumenChip { datos: datos }
Pressable {
    id: root

    required property ProposalData barData

    // El mouse está encima (para abrir el popup del slider).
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

    // Los dos íconos se cruzan: nunca cambia de golpe.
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
