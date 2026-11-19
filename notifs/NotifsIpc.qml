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
//     ./run.sh ipc call notifs simularRespuesta app título cuerpo   una de mentira que ofrece "Responder" (la respuesta queda en status)
//     ./run.sh ipc call notifs pila app         despliega o repliega la pila de esa app (lo mismo que el click)
//     ./run.sh ipc call notifs responder        abre el campo de respuesta de la tarjeta de adelante que lo ofrece
//     ./run.sh ipc call notifs pilaPanel app    lo mismo en el panel
//     ./run.sh ipc call notifs enviarRespuesta texto   manda lo escrito en la tarjeta que se está respondiendo (como Enter)
//     ./run.sh ipc call notifs cancelarRespuesta       lo mismo que Esc en el campo
//     ./run.sh ipc call notifs expirar KEY      le acaba el tiempo a esa tarjeta (las keys, en status: aVista)
//     ./run.sh ipc call notifs descartarUna KEY la descarta, como el click en una tarjeta suelta
//     ./run.sh ipc call notifs deslizarPrueba PX   fija cuánto corrió el deslizar de las tarjetas (-1 = el real), para probar sin mouse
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
        function simularRespuesta(app: string, titulo: string, cuerpo: string): string {
            Notifs.simulate(app, titulo, cuerpo, false, true);
            return Notifs.describe();
        }
        function pila(app: string): string {
            Notifs.toggleStack(app);
            return Notifs.describe();
        }
        function pilaPanel(app: string): string {
            Notifs.togglePanelStack(app);
            return Notifs.describe();
        }
        function enviarRespuesta(texto: string): string {
            Notifs.replyToCurrent(texto);
            return Notifs.describe();
        }
        function cancelarRespuesta(): string {
            Notifs.stopReply();
            return Notifs.describe();
        }
        function expirar(key: int): string {
            Notifs.expire(key);
            return Notifs.describe();
        }
        function descartarUna(key: int): string {
            Notifs.dismiss(key);
            return Notifs.describe();
        }
        function responder(): string {
            for (let i = 0; i < Notifs.popups.count; i++) {
                const p = Notifs.popups.get(i);
                if (!p.leaving && p.canReply) {
                    Notifs.startReply(p.key);
                    break;
                }
            }
            return Notifs.describe();
        }
        function deslizarPrueba(px: int): string {
            Notifs.swipePreview = px;
            return Notifs.describe();
        }
        function status(): string {
            return Notifs.describe();
        }
    }
}
