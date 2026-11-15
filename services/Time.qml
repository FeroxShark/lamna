pragma Singleton

import QtQuick
import Quickshell

// Hora y fecha del elemento siempre visible, con la misma API que
// maquetas/FakeData.qml. Esto ya es real: sale del reloj del sistema.
Singleton {
    id: root

    // `clock` y `locale` pueden no existir todavía en la primera evaluación
    // (al recargar el singleton): "" un instante en vez de un WARN.
    readonly property string time: clock ? Qt.formatDateTime(clock.date, "HH:mm") : ""
    // Día en nombre y número: "martes 6".
    readonly property string date: clock && locale ? locale.toString(clock.date, "dddd d") : ""
    // Con el mes, para la pantalla de bloqueo: "martes 6 de octubre".
    readonly property string longDate: clock && locale ? locale.toString(clock.date, "dddd d 'de' MMMM") : ""

    readonly property var locale: Qt.locale("es_AR")
    readonly property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
    }
}
