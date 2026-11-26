import QtQuick
import Quickshell
import qs.i18n

// La pantalla de bloqueo en una ventana normal, sin tomar el lock: para ver
// y probar la UI sin bloquear la sesión (ipc call bloqueo demo). Muestra lo
// del monitor del campo, o la de un lateral (demolateral). La contraseña se verifica con PAM igual; si está
// bien, la ventana se cierra. Es una toplevel: tiene la clase del proceso
// (shell-mixer, ver shell.qml).
FloatingWindow {
    id: win

    readonly property ShellScreen target: Quickshell.screens.find(s => s.name === Bloqueo.fieldScreen) ?? Quickshell.screens[0]

    title: I18n.tr("Lock (demo)")
    color: "black"
    implicitWidth: Math.round(target.width * 2 / 3)
    implicitHeight: Math.round(target.height * 2 / 3)

    BloqueoVista {
        id: view

        anchors.fill: parent
        screen: win.target
        lateral: Bloqueo.demoLateral
        Component.onCompleted: {
            forceActiveFocus();
            Bloqueo.demoView = view;
        }
        Component.onDestruction: {
            if (Bloqueo.demoView === view)
                Bloqueo.demoView = null;
        }
    }
}
