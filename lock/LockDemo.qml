import QtQuick
import Quickshell
import qs.i18n

// The lock screen in a normal window, without taking the lock: to see and test
// the UI without locking the session (ipc call lock demo). It shows what the
// field monitor shows, or a side one (demoside). The password is checked with
// PAM all the same; if it is right, the window closes. It is a toplevel: it has
// the process class (shell-mixer, see shell.qml).
FloatingWindow {
    id: win

    readonly property ShellScreen target: Quickshell.screens.find(s => s.name === Lock.fieldScreen) ?? Quickshell.screens[0]

    title: I18n.tr("Lock (demo)")
    color: "black"
    implicitWidth: Math.round(target.width * 2 / 3)
    implicitHeight: Math.round(target.height * 2 / 3)

    LockView {
        id: view

        anchors.fill: parent
        screen: win.target
        lateral: Lock.demoSide
        Component.onCompleted: {
            forceActiveFocus();
            Lock.demoView = view;
        }
        Component.onDestruction: {
            if (Lock.demoView === view)
                Lock.demoView = null;
        }
    }
}
