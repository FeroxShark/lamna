pragma Singleton

import QtQuick
import Quickshell

// Background apps. For now a stub with the API of maquetas/FakeData.qml: just
// the toggle's state, no app list.
Singleton {
    id: root

    // The background apps toggle.
    property bool backgroundApps: false
}
