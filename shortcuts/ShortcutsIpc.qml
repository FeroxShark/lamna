import QtQuick
import Quickshell
import Quickshell.Io

// IPC de la hoja de atajos. Lo llama el bind sugerido (docs/atajos.md):
//
//     qs -p /ruta/a/este/repo ipc call shortcuts toggle   en el monitor enfocado
//     ./run.sh ipc call shortcuts open | close
//     ./run.sh ipc call shortcuts at DP-2                 abre en ese monitor
//     ./run.sh ipc call shortcuts status | list | reload
//
// Para probar sin teclado (el input inyectado no pasa por el foco del
// compositor: las teclas reales las prueba Ferox):
//
//     ./run.sh ipc call shortcuts search text     escribe la consulta
//     ./run.sh ipc call shortcuts scroll 120       mueve la lista (px; negativo = arriba)
//     ./run.sh ipc call shortcuts reload             vuelve a leer hyprland.lua
//     ./run.sh ipc call shortcuts spam 10 3        10 toggles por segundo, 3 s
Scope {
    IpcHandler {
        id: mainIpc
        target: "shortcuts"

        function toggle(): string {
            Shortcuts.toggle("");
            return Shortcuts.describe();
        }
        function open(): string {
            Shortcuts.show("");
            return Shortcuts.describe();
        }
        function at(screen: string): string {
            Shortcuts.hide();
            Shortcuts.show(screen);
            return Shortcuts.describe();
        }
        function close(): string {
            Shortcuts.hide();
            return Shortcuts.describe();
        }
        function search(text: string): string {
            Shortcuts.query = text;
            return Shortcuts.describe();
        }
        function scroll(px: real): string {
            Shortcuts.scrollBy(px);
            return Shortcuts.describe();
        }
        function reload(): string {
            Shortcuts.refresh();
            return Shortcuts.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <toggles per second> <seconds>";
            Shortcuts.spamTest(perSecond, seconds);
            return Shortcuts.describe();
        }
        function status(): string {
            return Shortcuts.describe();
        }
        function list(): string {
            return Shortcuts.list();
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "atajos"

        function toggle(): string { return mainIpc.toggle(); }
        function abrir(): string { return mainIpc.open(); }
        function en(screen: string): string { return mainIpc.at(screen); }
        function cerrar(): string { return mainIpc.close(); }
        function buscar(text: string): string { return mainIpc.search(text); }
        function scroll(px: real): string { return mainIpc.scroll(px); }
        function leer(): string { return mainIpc.reload(); }
        function spam(perSecond: real, seconds: real): string { return mainIpc.spam(perSecond, seconds); }
        function status(): string { return mainIpc.status(); }
        function lista(): string { return mainIpc.list(); }
    }
    // lang-check: legacy-end
}
