import QtQuick
import Quickshell
import Quickshell.Io

// IPC de la vista de workspaces (probar sin teclado; el Super real lo prueba
// Ferox). `./run.sh ipc call barra asomar true` simula Super apretada: a
// Motion.overviewHoldMs la abre sola.
//
//     ./run.sh ipc call overview open             en el monitor enfocado
//     ./run.sh ipc call overview at DP-1          en ese monitor
//     ./run.sh ipc call overview close
//     ./run.sh ipc call overview toggle
//     ./run.sh ipc call overview spam 10 3        10 aperturas por segundo, 3 s
//     ./run.sh ipc call overview status
Scope {
    IpcHandler {
        target: "overview"

        function open(): string {
            Overview.show("");
            return Overview.describe();
        }
        function at(screen: string): string {
            Overview.show(screen);
            return Overview.describe();
        }
        function close(): string {
            Overview.hide();
            return Overview.describe();
        }
        function toggle(): string {
            Overview.toggle("");
            return Overview.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <opens per second> <seconds>"; // i18n: no
            Overview.spamTest(perSecond, seconds);
            return Overview.describe();
        }
        function status(): string {
            return Overview.describe();
        }
        // lang-check: legacy-start
        function abrir(): string { return open(); }
        function en(screen: string): string { return at(screen); }
        function cerrar(): string { return close(); }
        function alternar(): string { return toggle(); }
        // lang-check: legacy-end
    }
}
