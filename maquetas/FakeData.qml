import QtQuick
import Quickshell

// Datos de mentira para las maquetas (CLAUDE.md §6, Fase 3): todavía no hay
// servicios. Lo único real es la hora. Las tres variantes comparten una sola
// instancia, así que al cambiar de variante el estado no se pierde.
QtObject {
    id: root

    readonly property int workspaceCount: 5
    // Índice del workspace activo, desde 0.
    property int workspace: 0
    // El toggle de apps en segundo plano.
    property bool backgroundApps: false
    // De 0 a 1.
    property real volume: 0.45
    // Lo que mueve un paso de ruedita.
    readonly property real volumeStep: 0.05

    readonly property string time: Qt.formatDateTime(clock.date, "HH:mm")
    // Día en nombre y número: "martes 6".
    readonly property string date: locale.toString(clock.date, "dddd d")

    readonly property var locale: Qt.locale("es_AR")
    readonly property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
    }

    function nudgeVolume(steps: real) {
        volume = Math.max(0, Math.min(1, volume + steps * volumeStep));
    }
}
