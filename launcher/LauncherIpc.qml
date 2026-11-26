import QtQuick
import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC del launcher. Lo llama el bind de F19 (tap de Super, vía keyd):
//
//     qs -p /ruta/a/este/repo ipc call launcher toggle   en la pastilla del monitor enfocado
//     ./run.sh ipc call launcher open | close
//     ./run.sh ipc call launcher at DP-2                 abre en la pastilla de ese monitor
//     ./run.sh ipc call launcher status
//     ./run.sh ipc call launcher icons                   qué apps quedaron sin ícono y cuáles salieron de disco
//
// Para probar sin teclado (el input inyectado no pasa por el foco del
// compositor: las teclas reales las prueba Ferox):
//
//     ./run.sh ipc call launcher query firefox    escribe la consulta
//     ./run.sh ipc call launcher down | up        mueve la selección
//     ./run.sh ipc call launcher wheel 1          una muesca de ruedita (−1 = hacia abajo)
//     ./run.sh ipc call launcher scroll 4         la lista arranca en la fila 4
//     ./run.sh ipc call launcher enter            lanza la seleccionada
//     ./run.sh ipc call launcher spam 10 3        10 toggles por segundo, 3 s
Scope {
    IpcHandler {
        target: "launcher"

        function toggle(): string {
            Launcher.toggle("");
            return Launcher.describe();
        }
        function open(): string {
            Launcher.show("");
            return Launcher.describe();
        }
        function at(screen: string): string {
            Launcher.hide();
            Launcher.show(screen);
            return Launcher.describe();
        }
        function close(): string {
            Launcher.hide();
            return Launcher.describe();
        }
        function query(text: string): string {
            Launcher.query = text;
            return Launcher.describe();
        }
        function up(): string {
            Launcher.up();
            return Launcher.describe();
        }
        function down(): string {
            Launcher.down();
            return Launcher.describe();
        }
        function wheel(notches: real): string {
            Launcher.wheel(notches);
            return Launcher.describe();
        }
        function scroll(rows: real): string {
            Launcher.scrollTo(rows);
            return Launcher.describe();
        }
        function enter(): string {
            Launcher.activate(-1);
            return Launcher.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>"; // i18n: no
            Launcher.spamTest(perSecond, seconds);
            return Launcher.describe();
        }
        function status(): string {
            return Launcher.describe();
        }
        function icons(): string {
            return Services.Applications.describeIcons();
        }
        // lang-check: legacy-start
        function en(screen: string): string { return at(screen); }
        function iconos(): string { return icons(); }
        // lang-check: legacy-end
    }
}
