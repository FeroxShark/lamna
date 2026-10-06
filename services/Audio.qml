pragma Singleton

import QtQuick
import Quickshell

// Volumen de la salida por defecto. Por ahora es un stub con la API de
// maquetas/FakeData.qml y valores fijos; no toca el audio real.
Singleton {
    id: root

    // De 0 a 1.
    property real volume: 0.45
    // Lo que mueve un paso de ruedita.
    readonly property real volumeStep: 0.05

    function nudgeVolume(steps: real) {
        volume = Math.max(0, Math.min(1, volume + steps * volumeStep));
    }
}
