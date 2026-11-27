import QtQuick
import Quickshell
import Quickshell.Io
import qs.launcher

// IPC of the notifications:
//
//     ./run.sh ipc call notifs panel            opens or closes the panel (on the focused monitor)
//     ./run.sh ipc call notifs panelAt DP-1     same on that monitor (to test on a separate instance)
//     ./run.sh ipc call notifs history          the latest ones (• = unread), and marks them read
//     ./run.sh ipc call notifs dnd true|false   do not disturb (critical ones get through; history still records)
//     ./run.sh ipc call notifs toggleDnd        flips it (for a bind)
//     ./run.sh ipc call notifs dismiss          closes the ones on screen (they end up read)
//     ./run.sh ipc call notifs markRead         marks everything read without listing it
//     ./run.sh ipc call notifs clearAll         the panel's "Clear all": dismisses the unread ones (history stays)
//     ./run.sh ipc call notifs clear            empties the history ("Clear history", without asking)
//     ./run.sh ipc call notifs simulate app title body false   a fake one (true = critical), without the bus
//     ./run.sh ipc call notifs simulateReply app title body   a fake one that offers "Reply" (the reply shows in status)
//     ./run.sh ipc call notifs stack app        expands or collapses that app's stack (same as the click)
//     ./run.sh ipc call notifs reply            opens the reply field of the front card that offers it
//     ./run.sh ipc call notifs panelStack app   same in the panel
//     ./run.sh ipc call notifs sendReply text         sends the text on the card being replied to (like Enter)
//     ./run.sh ipc call notifs cancelReply             same as Esc in the field
//     ./run.sh ipc call notifs expire KEY       times that card out (keys are in status: visible)
//     ./run.sh ipc call notifs dismissOne KEY   dismisses it, like clicking a lone card
//     ./run.sh ipc call notifs swipeTest PX        pins how far the cards are swiped (-1 = the real value), to test without a mouse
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
