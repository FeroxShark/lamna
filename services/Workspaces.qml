pragma Singleton

import QtQuick
import Quickshell

// Workspaces de Hyprland. Por ahora es un stub con la API de
// maquetas/FakeData.qml y valores fijos; los datos reales llegan después.
Singleton {
    id: root

    readonly property int workspaceCount: 5
    // Índice del workspace activo, desde 0.
    property int workspace: 0
}
