import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme

// El lock de verdad (ext-session-lock-v1): mientras Bloqueo.locked, el
// compositor pone una superficie de esto en cada monitor, encima de todo, y
// el teclado y el mouse van solo acá. Cada una dibuja una BloqueoVista.
//
// Soltar el lock (locked = false) es lo único que desbloquea, y solo lo hace
// Bloqueo._finish() después de un PAM exitoso (o del autodesbloqueo de
// SHELL_BLOQUEO_PRUEBA). Si el proceso muere bloqueado, Hyprland deja la
// pantalla en rojo y la sesión sigue bloqueada (docs/bloqueo.md).
WlSessionLock {
    id: lock

    locked: Bloqueo.locked

    onSecureChanged: {
        Bloqueo.secure = secure;
        console.log(`bloqueo: lock ${secure ? "confirmado por el compositor" : "suelto"}`);
    }

    WlSessionLockSurface {
        id: surface

        color: Theme.surface

        BloqueoVista {
            anchors.fill: parent
            screen: surface.screen
            Component.onCompleted: forceActiveFocus()
        }
    }
}
