import QtQuick
import Quickshell
import Quickshell.Io

// IPC del portapapeles. Lo llama el bind de Super+V:
//
//     qs -p ~/Proyectos/shell ipc call portapapeles alternar   en el monitor enfocado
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
            Portapapeles.toggle("");
            return Portapapeles.describe();
        }
        function abrir(): string {
            Portapapeles.show("");
            return Portapapeles.describe();
        }
        function en(screen: string): string {
            Portapapeles.hide();
            Portapapeles.show(screen);
            return Portapapeles.describe();
        }
        function cerrar(): string {
            Portapapeles.hide();
            return Portapapeles.describe();
        }
        function buscar(text: string): string {
            Portapapeles.query = text;
            return Portapapeles.describe();
        }
        function down(): string {
            Portapapeles.down();
            return Portapapeles.describe();
        }
        function up(): string {
            Portapapeles.up();
            return Portapapeles.describe();
        }
        function wheel(notches: real): string {
            Portapapeles.wheel(notches);
            return Portapapeles.describe();
        }
        function enter(): string {
            Portapapeles.enter();
            return Portapapeles.describe();
        }
        function vaciar(): string {
            Portapapeles.askWipe();
            return Portapapeles.describe();
        }
        function confirmar(): string {
            Portapapeles.wipe();
            return Portapapeles.describe();
        }
        function esc(): string {
            Portapapeles.back();
            return Portapapeles.describe();
        }
        function menu(): string {
            Portapapeles.openMenu(-1, -1);
            return Portapapeles.describe();
        }
        function fijar(): string {
            Portapapeles.pin(-1);
            return Portapapeles.describe();
        }
        function desfijar(): string {
            Portapapeles.unpin(-1);
            return Portapapeles.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            Portapapeles.spamTest(perSecond, seconds);
            return Portapapeles.describe();
        }
        function status(): string {
            return Portapapeles.describe();
        }
        function lista(): string {
            return Portapapeles.list();
        }
    }
}
