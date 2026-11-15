import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.services as Services

// El velo de antes de apagar la pantalla (Services.Reposo, con "Atenuar
// antes de apagar"): oscurece la pantalla un minuto antes y se va al primer
// input. Overlay de borde a borde, sin input (máscara vacía: el click pasa a
// lo de abajo), mapeado desde el arranque y transparente mientras no hay
// velo. Namespace propio `atenuar-shell`, fuera de las reglas de blur: es un
// velo, no un vidrio. Entra despacio (`Motion.dimIn`) y sale con
// `snappyExit`. Solo existe donde el shell apaga la pantalla (la notebook).
PanelWindow {
    id: root

    // El nombre de la salida, aparte: leer `screen` dentro de `visible` es un
    // binding loop (la ventana renotifica `screen` al mapearse).
    readonly property string outputName: screen?.name ?? ""
    // Con un fullscreen en esta pantalla se desmapea (no corta el direct
    // scanout de un juego), salvo mientras haya velo.
    visible: !Services.Clients.fullscreenOn(outputName) || veil.value > 0
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.namespace: "atenuar-shell"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Spring {
        id: veil
        token: Services.Reposo.atenuado ? Motion.dimIn : Motion.snappyExit
        to: Services.Reposo.atenuado ? 1 : 0
        fade: true
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: veil.value
        visible: veil.value > 0
    }
}
