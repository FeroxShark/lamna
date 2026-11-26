import QtQuick
import Quickshell
import qs.i18n

// Datos de mentira para las maquetas (CLAUDE.md §6, Fase 3). Lo real es la
// hora, los workspaces (services/Workspaces) y el volumen (services/Audio).
// Las tres variantes comparten una sola instancia, así que al cambiar de
// variante el estado no se pierde.
QtObject {
    id: root

    // El toggle de apps en segundo plano.
    property bool backgroundApps: false

    readonly property string time: Qt.formatDateTime(clock.date, "HH:mm")
    // Día en nombre y número: "martes 6".
    readonly property string date: locale.toString(clock.date, "dddd d")
    // La fecha corta de la pastilla compacta: "mié 7" (Ferox, 2026-10-07).
    // Qt abrevia con punto ("mié."): se saca.
    readonly property string dateShort: locale.toString(clock.date, "ddd d").replace(/\./g, "")

    readonly property var locale: I18n.locale
    readonly property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
    }
}
