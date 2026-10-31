import QtQuick
import Quickshell
import qs.theme

// La ventana del visor: una ventana normal (toplevel xdg, no una capa). La
// clase es `visor-ferox` (el `//@ pragma AppId` de shell.qml).
FloatingWindow {
    id: win

    title: Visor.name === "" ? "Visor" : Visor.name
    color: Theme.surface
    visible: true
    implicitWidth: Theme.space.xxl * 40
    implicitHeight: Theme.space.xxl * 24

    Escena {
        anchors.fill: parent
        fullscreen: win.fullscreen
        onToggleFullscreen: win.fullscreen = !win.fullscreen
        onCloseRequested: Qt.quit()
    }
}
