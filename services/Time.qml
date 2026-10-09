pragma Singleton

import QtQuick
import Quickshell

// Hora y fecha del elemento siempre visible, con la misma API que
// maquetas/FakeData.qml. Esto ya es real: sale del reloj del sistema.
Singleton {
    id: root

    readonly property string time: Qt.formatDateTime(clock.date, "HH:mm")
    // Día en nombre y número: "martes 6".
    readonly property string date: locale.toString(clock.date, "dddd d")
    // Con el mes, para la pantalla de bloqueo: "martes 6 de octubre".
    readonly property string longDate: locale.toString(clock.date, "dddd d 'de' MMMM")

    readonly property var locale: Qt.locale("es_AR")
    readonly property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
    }
}
