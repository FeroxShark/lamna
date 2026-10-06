pragma Singleton

import QtQuick
import Quickshell

// Apps en segundo plano. Por ahora es un stub con la API de
// maquetas/FakeData.qml: solo el estado del toggle, sin lista de apps.
Singleton {
    id: root

    // El toggle de apps en segundo plano.
    property bool backgroundApps: false
}
