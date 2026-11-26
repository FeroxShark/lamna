import QtQuick
import Quickshell
import Quickshell.Io
import qs.launcher

// IPC de las notificaciones:
//
//     ./run.sh ipc call notifs panel            abre o cierra el panel (en el monitor enfocado)
//     ./run.sh ipc call notifs panelAt DP-1     lo mismo en ese monitor (para probar en una instancia aparte)
//     ./run.sh ipc call notifs history          las últimas (• = sin leer), y las marca leídas
//     ./run.sh ipc call notifs dnd true|false   no molestar (pasan las críticas; el historial guarda igual)
//     ./run.sh ipc call notifs toggleDnd        lo da vuelta (para un bind)
//     ./run.sh ipc call notifs dismiss          cierra las que están a la vista (quedan leídas)
//     ./run.sh ipc call notifs markRead         marca todo leído sin listarlo
//     ./run.sh ipc call notifs clearAll         "Borrar todo" del panel: descarta las sin leer (el historial queda)
//     ./run.sh ipc call notifs clear            vacía el historial ("Vaciar historial", sin preguntar)
//     ./run.sh ipc call notifs simulate app title body false   una de mentira (true = crítica), sin el bus
//     ./run.sh ipc call notifs simulateReply app title body   una de mentira que ofrece "Responder" (la respuesta queda en status)
//     ./run.sh ipc call notifs stack app        despliega o repliega la pila de esa app (lo mismo que el click)
//     ./run.sh ipc call notifs reply            abre el campo de respuesta de la tarjeta de adelante que lo ofrece
//     ./run.sh ipc call notifs panelStack app   lo mismo en el panel
//     ./run.sh ipc call notifs sendReply text         manda lo escrito en la tarjeta que se está respondiendo (como Enter)
//     ./run.sh ipc call notifs cancelReply             lo mismo que Esc en el campo
//     ./run.sh ipc call notifs expire KEY       le acaba el tiempo a esa tarjeta (las keys, en status: aVista)
//     ./run.sh ipc call notifs dismissOne KEY   la descarta, como el click en una tarjeta suelta
//     ./run.sh ipc call notifs swipeTest PX        fija cuánto corrió el deslizar de las tarjetas (-1 = el real), para probar sin mouse
//     ./run.sh ipc call notifs status
Scope {
    IpcHandler {
        target: "notifs"

        function panel(): string {
            Notifs.togglePanel(Launcher.focusedOutput());
            return Notifs.describe();
        }
        function panelAt(monitor: string): string {
            Notifs.togglePanel(monitor);
            return Notifs.describe();
        }
        function history(): string {
            const text = Notifs.historyText();
            Notifs.markRead();
            return text;
        }
        function dnd(on: bool): string {
            Notifs.setDnd(on);
            return Notifs.describe();
        }
        function toggleDnd(): string {
            Notifs.setDnd(!Notifs.dnd);
            return Notifs.describe();
        }
        function dismiss(): string {
            Notifs.dismissAll();
            return Notifs.describe();
        }
        function markRead(): string {
            Notifs.markRead();
            return Notifs.describe();
        }
        function clearAll(): string {
            Notifs.dismissUnread();
            return Notifs.describe();
        }
        function clear(): string {
            Notifs.clearHistory();
            return Notifs.describe();
        }
        function simulate(app: string, title: string, body: string, critical: bool): string {
            Notifs.simulate(app, title, body, critical);
            return Notifs.describe();
        }
        function simulateReply(app: string, title: string, body: string): string {
            Notifs.simulate(app, title, body, false, true);
            return Notifs.describe();
        }
        function stack(app: string): string {
            Notifs.toggleStack(app);
            return Notifs.describe();
        }
        function panelStack(app: string): string {
            Notifs.togglePanelStack(app);
            return Notifs.describe();
        }
        function sendReply(text: string): string {
            Notifs.replyToCurrent(text);
            return Notifs.describe();
        }
        function cancelReply(): string {
            Notifs.stopReply();
            return Notifs.describe();
        }
        function expire(key: int): string {
            Notifs.expire(key);
            return Notifs.describe();
        }
        function dismissOne(key: int): string {
            Notifs.dismiss(key);
            return Notifs.describe();
        }
        function reply(): string {
            for (let i = 0; i < Notifs.popups.count; i++) {
                const p = Notifs.popups.get(i);
                if (!p.leaving && p.canReply) {
                    Notifs.startReply(p.key);
                    break;
                }
            }
            return Notifs.describe();
        }
        function swipeTest(px: int): string {
            Notifs.swipePreview = px;
            return Notifs.describe();
        }
        function status(): string {
            return Notifs.describe();
        }
        // lang-check: legacy-start
        function panelEn(monitor: string): string { return panelAt(monitor); }
        function historial(): string { return history(); }
        function alternarDnd(): string { return toggleDnd(); }
        function descartar(): string { return dismiss(); }
        function leidas(): string { return markRead(); }
        function borrarTodo(): string { return clearAll(); }
        function borrar(): string { return clear(); }
        function simular(app: string, titulo: string, cuerpo: string, critica: bool): string { return simulate(app, titulo, cuerpo, critica); }
        function simularRespuesta(app: string, titulo: string, cuerpo: string): string { return simulateReply(app, titulo, cuerpo); }
        function pila(app: string): string { return stack(app); }
        function pilaPanel(app: string): string { return panelStack(app); }
        function enviarRespuesta(texto: string): string { return sendReply(texto); }
        function cancelarRespuesta(): string { return cancelReply(); }
        function expirar(key: int): string { return expire(key); }
        function descartarUna(key: int): string { return dismissOne(key); }
        function responder(): string { return reply(); }
        function deslizarPrueba(px: int): string { return swipeTest(px); }
        // lang-check: legacy-end
    }
}
