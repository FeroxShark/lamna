import QtQuick
import Quickshell
import Quickshell.Io

// IPC de la vista de workspaces (probar sin teclado; el Super real lo prueba
// Ferox). `./run.sh ipc call barra asomar true` simula Super apretada: a
// Motion.overviewHoldMs la abre sola.
//
//     ./run.sh ipc call overview abrir            en el monitor enfocado
//     ./run.sh ipc call overview en DP-1          en ese monitor
//     ./run.sh ipc call overview cerrar
//     ./run.sh ipc call overview alternar
//     ./run.sh ipc call overview spam 10 3        10 aperturas por segundo, 3 s
//     ./run.sh ipc call overview status
Scope {
    IpcHandler {
        target: "overview"

        function abrir(): string {
            Overview.show("");
            return Overview.describe();
        }
        function en(screen: string): string {
            Overview.show(screen);
            return Overview.describe();
        }
        function cerrar(): string {
            Overview.hide();
            return Overview.describe();
        }
        function alternar(): string {
            Overview.toggle("");
            return Overview.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <aperturas por segundo> <segundos>";
            Overview.spamTest(perSecond, seconds);
            return Overview.describe();
        }
        function status(): string {
            return Overview.describe();
        }
    }
}
