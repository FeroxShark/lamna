pragma Singleton

import QtQuick
import Quickshell

// Lo que Surface necesita para refractar (docs/vidrio-liquido.md): qué
// imagen de fondo de pantalla hay detrás de cada monitor. La pone Fondo
// (fondo/Fondo.qml se registra acá al arrancar), así qs.ui no importa
// qs.fondo, que ya importa qs.ui.
//
//     Liquido.wallOf("DP-2")     "file:///…jpg", o "" si no hay qué refractar
//
// "" cuando el fondo es un video (lo que se ve se mueve y la imagen fija no
// coincidiría), cuando no hay fondo o cuando se apagó con SHELL_LIQUIDO=0.
// Ahí el vidrio queda como siempre: tinte sobre el blur de Hyprland (el
// brillo del borde sigue).
Singleton {
    id: root

    readonly property bool enabled: Quickshell.env("SHELL_LIQUIDO") !== "0"
    // SHELL_LIQUIDO=forzar: refracta aunque haya una ventana debajo (solo
    // para capturas y pruebas).
    readonly property bool forced: Quickshell.env("SHELL_LIQUIDO") === "forzar"
    // Fondo (qs.fondo), o null si nadie lo registró.
    property var fondo: null

    function wallOf(output: string): string {
        if (!enabled || !fondo || !output)
            return "";
        const path = fondo.pathOf(output);
        if (!path || fondo.isVideo(path))
            return "";
        return "file://" + path;
    }
}
