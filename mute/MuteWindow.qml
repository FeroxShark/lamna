import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.services as Services

// El marco rojo de una pantalla mientras el micrófono está muteado
// (Services.MicMute). Overlay de borde a borde, sin input (máscara vacía: el
// click pasa a lo de abajo), mapeado desde el arranque: cerrado es
// transparente. Namespace propio `mute-borde-shell`, fuera de las reglas de
// blur: es un velo, no un vidrio. Entra con `gentle`, se calma a su nivel
// de reposo y sale más rápido; sin loops. La gota vive en la ventana de la pastilla (maquetas/MaquetaA).
PanelWindow {
    id: root

    // El nombre de la salida, aparte: leer `screen` dentro de `visible`
    // es un binding loop (la ventana renotifica `screen` al mapearse).
    readonly property string outputName: screen?.name ?? ""
    // Con un fullscreen en esta pantalla se desmapea (Clients.fullscreenOn),
    // salvo mientras haya marco que mostrar: el mute es un aviso que importa.
    visible: !Services.Clients.fullscreenOn(outputName) || Services.MicMute.muted || edge.value > 0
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

    // Al mutear el marco aparece entero y, pasado `muteHoldMs`, se calma a
    // su nivel de reposo: sin loops (cero costo en reposo), pero no queda
    // estático ni gritando.
    property bool calm: false
    Connections {
        target: Services.MicMute
        function onMutedChanged() {
            root.calm = false;
            if (Services.MicMute.muted)
                hold.restart();
            else
                hold.stop();
        }
    }
    Component.onCompleted: if (Services.MicMute.muted) hold.start()
    Timer {
        id: hold
        interval: Motion.muteHold
        onTriggered: root.calm = true
    }

    Spring {
        id: edge
        token: !Services.MicMute.muted ? Motion.gentleExit : root.calm ? Motion.muteSettle : Motion.gentle
        to: !Services.MicMute.muted ? 0 : root.calm ? Theme.muteFrameRest : 1
        fade: true
    }

    EdgeFrame {
        anchors.fill: parent
        amount: edge.value
    }
}
