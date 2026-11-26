import QtQuick
import Quickshell
import Quickshell.Io

// IPC del fondo y del selector:
//
//     qs -p /ruta/a/este/repo ipc call fondos toggle     el selector, en el monitor enfocado
//     ./run.sh ipc call fondos open | close
//     ./run.sh ipc call fondos en DP-2                   abre en ese monitor
//     ./run.sh ipc call fondos next | prev | go N        mueve la selección (con preview)
//     ./run.sh ipc call fondos enter                     aplica a todos (Enter)
//     ./run.sh ipc call fondos aqui                      aplica solo a este monitor (Shift+Enter)
//     ./run.sh ipc call fondos esc                       cierra y vuelve al que estaba
//     ./run.sh ipc call fondos rescan                    relee el directorio
//     ./run.sh ipc call fondos aleatorio 5m|15m|30m|1h|3h|off|status|ya   fondo aleatorio (ya = cambia ahora)
//     ./run.sh ipc call fondos spam 10 3                 10 toggles por segundo, 3 s
//     ./run.sh ipc call fondos status | list
//     ./run.sh ipc call fondos acento                    el acento sacado del fondo
//     ./run.sh ipc call fondos recorte                   el personaje recortado (reloj del bloqueo detrás)
//
//     qs -p /ruta/a/este/repo ipc call fondo poner RUTA [SALIDA]   lo mismo que fondo-poner
//     ./run.sh ipc call fondo status
Scope {
    // El fondo aleatorio tiene que estar vivo aunque nadie abra el selector
    // (lee su intervalo guardado y arma el reloj al arrancar), y el acento
    // del fondo también (fondo/Acento), y el recorte del personaje para el
    // bloqueo (fondo/Recorte), así está hecho antes de bloquear.
    Component.onCompleted: {
        Aleatorio.describe();
        Acento.describe();
        Recorte.describe();
    }

    IpcHandler {
        target: "fondos"

        // El acento sacado del fondo (fondo/Acento): de qué imagen, qué color
        // y si se usa (Configuración → Colores, "Seguir al fondo").
        function acento(): string {
            return Acento.describe();
        }
        // El personaje recortado del fondo del principal (fondo/Recorte): si
        // el reloj del bloqueo va detrás o adelante, y por qué.
        function recorte(): string {
            return Recorte.describe();
        }
        function toggle(): string {
            Fondos.toggle("");
            return Fondos.describe();
        }
        function open(): string {
            Fondos.show("");
            return Fondos.describe();
        }
        function en(screen: string): string {
            Fondos.show(screen);
            return Fondos.describe();
        }
        function close(): string {
            Fondos.hide();
            return Fondos.describe();
        }
        function esc(): string {
            Fondos.hide();
            return Fondos.describe();
        }
        function next(): string {
            Fondos.next();
            return Fondos.describe();
        }
        function prev(): string {
            Fondos.prev();
            return Fondos.describe();
        }
        function go(index: int): string {
            Fondos.select(index);
            return Fondos.describe();
        }
        function enter(): string {
            Fondos.apply(false);
            return Fondos.describe() + " " + Fondo.describe();
        }
        function aqui(): string {
            Fondos.apply(true);
            return Fondos.describe() + " " + Fondo.describe();
        }
        function rescan(): string {
            Fondos.rescan();
            return Fondos.describe();
        }
        function aleatorio(modo: string): string {
            if (modo === "ya") {
                const puesto = Aleatorio.sortear();
                return (puesto ? "puesto " + puesto : "sin candidatos") + " " + Aleatorio.describe();
            }
            if (modo !== "" && modo !== "status" && !Aleatorio.poner(modo))
                return `uso: aleatorio <${Aleatorio.modos.join("|")}|status|ya>`;
            return Aleatorio.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            Fondos.spamTest(perSecond, seconds);
            return Fondos.describe();
        }
        function status(): string {
            return Fondos.describe() + " " + Aleatorio.describe() + " " + Fondo.describe();
        }
        function list(): string {
            return Fondos.list();
        }
    }

    IpcHandler {
        target: "fondo"

        function poner(path: string, output: string): string {
            Fondo.poner(path, output);
            return Fondo.describe();
        }
        function status(): string {
            return Fondo.describe();
        }
    }
}
