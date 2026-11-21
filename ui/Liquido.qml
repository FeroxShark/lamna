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
// "" cuando no hay fondo o cuando se apagó con SHELL_LIQUIDO=0. Con un video
// es su frame fijo (el de fondo/miniaturas.sh) y `movingOn` es true.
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
        if (!path)
            return "";
        return "file://" + fondo.imageOf(path);
    }
    // El fondo se mueve (video): la imagen es un frame fijo, así que solo se
    // refracta el borde (donde el esmerilado y la curva tapan la diferencia)
    // y el centro queda con el blur de Hyprland, que sí ve el video.
    function movingOn(output: string): bool {
        return !!fondo && !!output && fondo.isVideo(fondo.pathOf(output));
    }
}
