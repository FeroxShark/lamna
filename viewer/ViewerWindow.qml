import QtQuick
import Quickshell
import qs.i18n
import qs.theme

// La ventana del visor: una ventana normal (toplevel xdg, no una capa). La
// clase es `visor-ferox` (el `//@ pragma AppId` de shell.qml).
FloatingWindow {
    id: win

    title: Viewer.name === "" ? I18n.tr("Viewer") : Viewer.name
    color: Theme.surface
    visible: true
    implicitWidth: Theme.space.xxl * 40
    implicitHeight: Theme.space.xxl * 24

    // Cerrar la ventana (Esc, el cierre de Hyprland o Super+Q) termina el
    // proceso: los videos se paran antes y, si algo cuelga, se mata a los 1,5 s.
    onVisibleChanged: {
        if (!visible)
            escena.salir();
    }

    Scene {
        id: escena

        anchors.fill: parent
        fullscreen: win.fullscreen
        onToggleFullscreen: win.fullscreen = !win.fullscreen
        onCloseRequested: escena.salir()
    }
}
