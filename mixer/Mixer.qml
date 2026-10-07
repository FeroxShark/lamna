pragma Singleton

import QtQuick
import Quickshell
import qs.debug
import qs.theme

// Estado del mixer (audio-diseno.md §2 B). La vista es MixerWindow, una capa
// propia en el monitor derecho (DP-1, SHELL_MIXER_OUTPUT), mapeada desde el
// arranque; el IPC está en MixerIpc.
//
//     Mixer.toggle() / show() / hide()
//
// v1 (decidido por Ferox 2026-10-07): volumen y mute por app (tope 150 %,
// tramo ámbar sobre 100 %, doble click vuelve a 100 %), salida general
// (volumen y elegir salida) y micrófono (volumen, mute y elegir entrada).
// Sin ruteo por app, sin combos, sin DeepFilter, sin VU. Los datos salen de
// services/Audio; acá no hay comandos.
Singleton {
    id: root

    property bool open: false
    // Salida donde vive: el monitor derecho.
    readonly property string outputName: Quickshell.env("SHELL_MIXER_OUTPUT") || "DP-1"
    // Filas de apps instanciadas (ranuras fijas, recicladas): más apps que
    // esto se cuentan en un "+N" al pie.
    readonly property int maxRows: 8
    readonly property int rowH: Theme.hitTarget + Theme.space.sm
    readonly property int panelW: Theme.space.xxl * 13

    // Para `status` y el checklist (Debug.spamTargets).
    readonly property string spamName: "mixer"
    property int opens: 0
    property int outsideClicks: 0
    property int spamLeft: 0
    property real maxStep: 0
    // Lo pone la vista.
    property bool animating: false
    property bool mapped: false
    readonly property bool spamQuiet: !open && !animating
    property bool shown: false
    onShownChanged: {
        if (shown !== open) {
            if (shown)
                show();
            else
                hide();
        }
    }
    onOpenChanged: shown = open

    function show() {
        if (open)
            return;
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle() {
        if (open)
            hide();
        else
            show();
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `mixer=${open ? "on" : "off"} monitor=${outputName} mapeado=${mapped} animando=${animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} clicksAfuera=${outsideClicks}`;
    }

    Component.onCompleted: Debug.registrar(root)

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            root.toggle();
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }
}
