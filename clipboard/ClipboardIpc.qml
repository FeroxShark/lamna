import QtQuick
import Quickshell
import Quickshell.Io

// IPC del portapapeles. Lo llama el bind de Super+V:
//
//     qs -p /ruta/a/este/repo ipc call portapapeles alternar   en el monitor enfocado
//     ./run.sh ipc call portapapeles abrir | cerrar
//     ./run.sh ipc call portapapeles en DP-2                   abre en ese monitor
//     ./run.sh ipc call portapapeles status | lista
//
// Para probar sin teclado (el input inyectado no pasa por el foco del
// compositor: las teclas reales las prueba Ferox):
//
//     ./run.sh ipc call portapapeles buscar texto     escribe la consulta
//     ./run.sh ipc call portapapeles down | up        mueve la selección
//     ./run.sh ipc call portapapeles wheel -1         una muesca de ruedita hacia abajo
//     ./run.sh ipc call portapapeles enter            copia la elegida y cierra
//     ./run.sh ipc call portapapeles vaciar           pide la confirmación
//     ./run.sh ipc call portapapeles confirmar        vacía (con la confirmación pedida)
//     ./run.sh ipc call portapapeles esc
//     ./run.sh ipc call portapapeles menu             el menú de la elegida (como el click derecho)
//     ./run.sh ipc call portapapeles fijar            fija la elegida (desfijar: la suelta)
//     ./run.sh ipc call portapapeles spam 10 3        10 toggles por segundo, 3 s
Scope {
    IpcHandler {
        target: "portapapeles"

        function alternar(): string {
            Clipboard.toggle("");
            return Clipboard.describe();
        }
        function abrir(): string {
            Clipboard.show("");
            return Clipboard.describe();
        }
        function en(screen: string): string {
            Clipboard.hide();
            Clipboard.show(screen);
            return Clipboard.describe();
        }
        function cerrar(): string {
            Clipboard.hide();
            return Clipboard.describe();
        }
        function buscar(text: string): string {
            Clipboard.query = text;
            return Clipboard.describe();
        }
        function down(): string {
            Clipboard.down();
            return Clipboard.describe();
        }
        function up(): string {
            Clipboard.up();
            return Clipboard.describe();
        }
        function wheel(notches: real): string {
            Clipboard.wheel(notches);
            return Clipboard.describe();
        }
        function enter(): string {
            Clipboard.enter();
            return Clipboard.describe();
        }
        function vaciar(): string {
            Clipboard.askWipe();
            return Clipboard.describe();
        }
        function confirmar(): string {
            Clipboard.wipe();
            return Clipboard.describe();
        }
        function esc(): string {
            Clipboard.back();
            return Clipboard.describe();
        }
        function menu(): string {
            Clipboard.openMenu(-1, -1);
            return Clipboard.describe();
        }
        function fijar(): string {
            Clipboard.pin(-1);
            return Clipboard.describe();
        }
        function desfijar(): string {
            Clipboard.unpin(-1);
            return Clipboard.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            Clipboard.spamTest(perSecond, seconds);
            return Clipboard.describe();
        }
        function status(): string {
            return Clipboard.describe();
        }
        function lista(): string {
            return Clipboard.list();
        }
    }
}
