import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme

// The real lock (ext-session-lock-v1): while Lock.locked, the compositor puts a
// surface of this on every monitor, on top of everything, and keyboard and
// mouse go only here. Each one draws a LockView.
//
// Releasing the lock (locked = false) is the only thing that unlocks, and only
// Lock._finish() does it after a successful PAM (or the SHELL_LOCK_TEST
// auto-unlock). If the process dies while locked, Hyprland leaves the screen red
// and the session stays locked (docs/bloqueo.md).
WlSessionLock {
    id: lock

    locked: Lock.locked

    onSecureChanged: {
        Lock.secure = secure;
        console.log(`lock: ${secure ? "confirmed by the compositor" : "released"}`);
    }

    WlSessionLockSurface {
        id: surface

        color: Theme.surface

        LockView {
            anchors.fill: parent
            screen: surface.screen
            Component.onCompleted: forceActiveFocus()
        }
    }
}
