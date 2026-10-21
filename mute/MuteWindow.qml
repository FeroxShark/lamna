import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.services as Services

// El marco rojo de una pantalla mientras el micrófono está muteado
// (Services.MicMute). Overlay de borde a borde, sin input (máscara vacía: el
// click pasa a lo de abajo), mapeado desde el arranque: cerrado es
// transparente. Namespace propio `mute-borde-shell`, fuera de las reglas de
// blur: es un velo, no un vidrio. Entra con `gentle` y sale más rápido; sin
// loops. La gota vive en la ventana de la pastilla (maquetas/MaquetaA).
PanelWindow {
    id: root

    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.namespace: "mute-borde-shell"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Spring {
        id: edge
        token: Services.MicMute.muted ? Motion.gentle : Motion.gentleExit
        to: Services.MicMute.muted ? 1 : 0
        fade: true
    }

    Borde {
        anchors.fill: parent
        amount: edge.value
    }
}
