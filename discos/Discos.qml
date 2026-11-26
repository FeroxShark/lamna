pragma Singleton

import QtQuick
import Quickshell
import qs.theme
import qs.services as Services

// Estado de la ventana Discos (pedido de Ferox 2026-10-11, forma elegida el
// 2026-10-12: una ventanita como la del mezclador). La vista es DiscosWindow,
// una ventana normal con título "Discos" que se queda abierta hasta que
// Ferox la cierre; el IPC está en DiscosIpc.
//
//     Discos.toggle() / show() / hide()
//
// Es solo para mirar: qué discos y pendrives hay en esta PC y en el servidor,
// con sus particiones y lo ocupado. No monta, no expulsa, no escribe. Los
// datos salen de services/Discos; acá no hay comandos.
Singleton {
    id: root

    property bool open: false
    // Lo pone la vista: la ventana tiene el foco de teclado.
    property bool focused: false

    // Medidas: columnas (esta PC y, si hay, el servidor) del ancho del mezclador.
    readonly property int pad: Theme.space.lg
    readonly property int gap: Theme.space.lg
    readonly property int colW: Theme.space.xxl * 13
    readonly property int titleH: Theme.hitTarget + Theme.space.sm
    readonly property int cardPad: Theme.space.md
    readonly property int cardGap: Theme.space.sm
    // La cabecera de un disco (nombre y renglón de datos), el aviso de uno
    // que no responde o está vacío, y cada partición (dos renglones).
    readonly property int headH: Theme.hitTarget + Theme.space.sm
    readonly property int noteH: Theme.space.xl
    readonly property int partH: Theme.hitTarget + Theme.space.xs
    // Tope del alto de las listas: lo que no entra se recorre con la rueda.
    readonly property int listMin: Theme.space.xxl * 8
    readonly property int listMax: Theme.space.xxl * 21

    // Para `status`.
    property int opens: 0
    property int focuses: 0

    // show() con la ventana ya abierta la enfoca (DiscosWindow), en vez de
    // abrir otra. toggle() cierra solo si ya estaba enfocada.
    signal focusRequested

    function show() {
        // Abrir (o volver a pedirla) relee todo: lo ocupado no avisa solo, y
        // el servidor, además de acá y con el botón, se relee solo mientras
        // la ventana está a la vista (Services.Discos.watching).
        Services.Discos.refresh();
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

    function cardHeight(disk: var): int {
        const parts = disk.particiones.length;
        return cardPad * 2 + headH + (disk.estado !== "ok" ? noteH : 0) + parts * partH;
    }
    function listHeight(disks: var): int {
        let h = 0;
        for (const d of disks)
            h += cardHeight(d) + cardGap;
        return Math.max(0, h - cardGap);
    }

    function describe(): string {
        return `discos=${open ? "on" : "off"} enfocada=${focused} aperturas=${opens} enfoques=${focuses}`;
    }
}
