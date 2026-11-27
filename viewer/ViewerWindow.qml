import QtQuick
import Quickshell
import qs.i18n
import qs.theme

// The viewer window: a normal window (xdg toplevel, not a layer). Its class
// is `visor-ferox` (the `//@ pragma AppId` in shell.qml).
FloatingWindow {
    id: win

    title: Viewer.name === "" ? I18n.tr("Viewer") : Viewer.name
    color: Theme.surface
    visible: true
    implicitWidth: Theme.space.xxl * 40
    implicitHeight: Theme.space.xxl * 24

    // Closing the window (Esc, Hyprland's close or Super+Q) ends the process:
    // videos are stopped first and, if something hangs, it is killed after 1.5 s.
    onVisibleChanged: {
        if (!visible)
            scene.shutdownAndQuit();
    }

    Scene {
        id: scene

        anchors.fill: parent
        fullscreen: win.fullscreen
        onToggleFullscreen: win.fullscreen = !win.fullscreen
        onCloseRequested: scene.shutdownAndQuit()
    }
}
