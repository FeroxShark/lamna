import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services as Services

// La capa del efecto del cursor entre monitores de una pantalla
// (Services.CursorFx). Overlay de borde a borde, sin input (máscara vacía:
// el click pasa a lo de abajo) y sin zona exclusiva. Namespace propio
// `cursor-borde-shell`, fuera de `^shell-.*$`: es un velo, no un vidrio, y
// no lleva blur. Dos franjas (Efecto) por pantalla, para que un cruce
// seguido no corte al anterior. Está mapeada mientras el efecto está
// prendido (modo distinto de Apagado y sin modo gamer: ahí no estorba a un
// juego a pantalla completa), no por cruce; las franjas se esconden solas
// al terminar.
PanelWindow {
    id: root

    property int next: 0
    readonly property var slots: [a, b]

    // El nombre de la salida, aparte: leer `screen` dentro de `visible`
    // es un binding loop (la ventana renotifica `screen` al mapearse).
    readonly property string outputName: screen?.name ?? ""
    // Con un fullscreen en esta pantalla tampoco (Clients.fullscreenOn).
    visible: Services.CursorFx.enabled && !Services.Clients.fullscreenOn(outputName)
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.namespace: "cursor-borde-shell"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Un cruce seguido en el mismo borde y cerca de uno que suena lo reinicia
    // (no se apilan dos luces hasta saturar); si no, una franja libre; si las
    // dos suenan, la que está más apagada.
    function place(edge: int, along: real, echo: bool) {
        let slot = slots.find(s => s.busy && s.edgeIndex === edge && Math.abs(s.along - along) < s.stripLength);
        if (!slot)
            slot = slots.find(s => !s.busy);
        if (!slot)
            slot = a.fresh <= b.fresh ? a : b;
        slot.fire(edge, along, echo);
    }

    Connections {
        target: Services.CursorFx

        function onCrossed(enters: string, leaves: string, edge: int, along: real) {
            const mode = Services.Settings.cursorMode;
            if (root.screen.name === enters)
                root.place(edge, along - (edge < 2 ? root.screen.y : root.screen.x), false);
            else if (root.screen.name === leaves && (mode === "seam" || mode === "mixed"))
                root.place(edge ^ 1, along - (edge < 2 ? root.screen.y : root.screen.x), true);
        }
    }

    EdgeEffect {
        id: a

        areaWidth: root.width
        areaHeight: root.height
    }
    EdgeEffect {
        id: b

        areaWidth: root.width
        areaHeight: root.height
    }
}
