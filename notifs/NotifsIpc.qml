import QtQuick
import Quickshell
import Quickshell.Io
import qs.launcher

// IPC de las notificaciones:
//
//     ./run.sh ipc call notifs panel            abre o cierra el panel (en el monitor enfocado)
//     ./run.sh ipc call notifs panelEn DP-1     lo mismo en ese monitor (para probar en una instancia aparte)
//     ./run.sh ipc call notifs historial        las últimas (• = sin leer), y las marca leídas
//     ./run.sh ipc call notifs dnd true|false   no molestar (pasan las críticas; el historial guarda igual)
//     ./run.sh ipc call notifs alternarDnd      lo da vuelta (para un bind)
//     ./run.sh ipc call notifs descartar        cierra las que están a la vista (quedan leídas)
//     ./run.sh ipc call notifs leidas           marca todo leído sin listarlo
//     ./run.sh ipc call notifs borrarTodo       "Borrar todo" del panel: descarta las sin leer (el historial queda)
//     ./run.sh ipc call notifs borrar           vacía el historial ("Vaciar historial", sin preguntar)
//     ./run.sh ipc call notifs simular app título cuerpo false   una de mentira (true = crítica), sin el bus
//     ./run.sh ipc call notifs status
Scope {
    IpcHandler {
        target: "notifs"

        function panel(): string {
            Notifs.togglePanel(Launcher.focusedOutput());
            return Notifs.describe();
        }
        function panelEn(monitor: string): string {
            Notifs.togglePanel(monitor);
            return Notifs.describe();
        }
        function historial(): string {
            const text = Notifs.historyText();
            Notifs.markRead();
            return text;
        }
        function dnd(on: bool): string {
            Notifs.setDnd(on);
            return Notifs.describe();
        }
        function alternarDnd(): string {
            Notifs.setDnd(!Notifs.dnd);
            return Notifs.describe();
        }
        function descartar(): string {
            Notifs.dismissAll();
            return Notifs.describe();
        }
        function leidas(): string {
            Notifs.markRead();
            return Notifs.describe();
        }
        function borrarTodo(): string {
            Notifs.dismissUnread();
            return Notifs.describe();
        }
        function borrar(): string {
            Notifs.clearHistory();
            return Notifs.describe();
        }
        function simular(app: string, titulo: string, cuerpo: string, critica: bool): string {
            Notifs.simulate(app, titulo, cuerpo, critica);
            return Notifs.describe();
        }
        function status(): string {
            return Notifs.describe();
        }
    }
}
