pragma Singleton

import QtQuick
import Quickshell
import qs.theme

// Estado del mixer (audio-diseno.md §2 B). La vista es MixerWindow, una
// ventana normal (clase shell-mixer, título "Mezclador") que se queda abierta
// hasta que Ferox la cierre; el IPC está en MixerIpc.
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
    // Filas de apps instanciadas (ranuras fijas, recicladas): más apps que
    // esto se cuentan en un "+N" al pie.
    readonly property int maxRows: 8
    readonly property int rowH: Theme.hitTarget + Theme.space.sm
    readonly property int panelW: Theme.space.xxl * 13

    // Lo pone la vista: la ventana tiene el foco de teclado.
    property bool focused: false

    // Para `status`.
    property int opens: 0
    property int focuses: 0

    // show() con la ventana ya abierta la enfoca (MixerWindow), en vez de
    // abrir otra. toggle() cierra solo si ya estaba enfocada.
    signal focusRequested

    function show() {
        if (open) {
            focuses += 1;
            focusRequested();
            return;
        }
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle() {
        if (open && focused)
            hide();
        else
            show();
    }

    function describe(): string {
        return `mixer=${open ? "on" : "off"} enfocada=${focused} aperturas=${opens} enfoques=${focuses}`;
    }
}
