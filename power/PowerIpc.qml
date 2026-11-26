import QtQuick
import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC del menú de apagado:
//
//     qs -p /ruta/a/este/repo ipc call power toggle
//     ./run.sh ipc call power open | close       en la pastilla del monitor enfocado
//     ./run.sh ipc call power at DP-2            abre en la pastilla de ese monitor
//     ./run.sh ipc call power status
//
// Para probar sin teclado ni mouse (el input inyectado no pasa por el foco
// del compositor: las teclas reales las prueba Ferox):
//
//     ./run.sh ipc call power dry                prende o apaga el modo seco:
//                                                 en seco el comando se loguea y no corre
//     ./run.sh ipc call power down | up          mueve la selección
//     ./run.sh ipc call power enter              ejecuta la elegida (¡en seco para probar!)
//     ./run.sh ipc call power spam 10 3          10 toggles por segundo, 3 s
Scope {
    IpcHandler {
        target: "power"

        function toggle(): string {
            Power.toggle("");
            return Power.describe();
        }
        function open(): string {
            Power.show("");
            return Power.describe();
        }
        function close(): string {
            Power.hide();
            return Power.describe();
        }
        function at(screen: string): string {
            Power.hide();
            Power.show(screen);
            return Power.describe();
        }
        function up(): string {
            Power.up();
            return Power.describe();
        }
        function down(): string {
            Power.down();
            return Power.describe();
        }
        function enter(): string {
            Power.activate(-1);
            return Power.describe();
        }
        function dry(): string {
            Services.Power.dry = !Services.Power.dry;
            return Power.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>"; // i18n: no
            Power.spamTest(perSecond, seconds);
            return Power.describe();
        }
        function status(): string {
            return Power.describe();
        }
        // lang-check: legacy-start
        function en(screen: string): string { return at(screen); }
        function seco(): string { return dry(); }
        // lang-check: legacy-end
    }
}
