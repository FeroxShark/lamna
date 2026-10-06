pragma Singleton

import QtQuick
import Quickshell

// Apagado. Por ahora es un stub: FakeData no tenía nada de esto y todavía no
// está decidido si apaga directo, pide confirmación o abre un menú.
Singleton {
    id: root

    // No hace nada hasta que exista el servicio real.
    function powerOff() {
    }
}
