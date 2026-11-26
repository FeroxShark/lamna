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
        Shuffle.describe();
        Accent.describe();
        Cutout.describe();
    }

    IpcHandler {
        target: "fondos"

        // El acento sacado del fondo (fondo/Acento): de qué imagen, qué color
        // y si se usa (Configuración → Colores, "Seguir al fondo").
        function acento(): string {
            return Accent.describe();
        }
        // El personaje recortado del fondo del principal (fondo/Recorte): si
        // el reloj del bloqueo va detrás o adelante, y por qué.
        function recorte(): string {
            return Cutout.describe();
        }
        function toggle(): string {
            WallpaperPicker.toggle("");
            return WallpaperPicker.describe();
        }
        function open(): string {
            WallpaperPicker.show("");
            return WallpaperPicker.describe();
        }
        function en(screen: string): string {
            WallpaperPicker.show(screen);
            return WallpaperPicker.describe();
        }
        function close(): string {
            WallpaperPicker.hide();
            return WallpaperPicker.describe();
        }
        function esc(): string {
            WallpaperPicker.hide();
            return WallpaperPicker.describe();
        }
        function next(): string {
            WallpaperPicker.next();
            return WallpaperPicker.describe();
        }
        function prev(): string {
            WallpaperPicker.prev();
            return WallpaperPicker.describe();
        }
        function go(index: int): string {
            WallpaperPicker.select(index);
            return WallpaperPicker.describe();
        }
        function enter(): string {
            WallpaperPicker.apply(false);
            return WallpaperPicker.describe() + " " + Wallpaper.describe();
        }
        function aqui(): string {
            WallpaperPicker.apply(true);
            return WallpaperPicker.describe() + " " + Wallpaper.describe();
        }
        function rescan(): string {
            WallpaperPicker.rescan();
            return WallpaperPicker.describe();
        }
        function aleatorio(modo: string): string {
            if (modo === "ya") {
                const puesto = Shuffle.roll();
                return (puesto ? "puesto " + puesto : "sin candidatos") + " " + Shuffle.describe();
            }
            if (modo !== "" && modo !== "status" && !Shuffle.apply(modo))
                return `uso: aleatorio <${Shuffle.modes.join("|")}|status|ya>`;
            return Shuffle.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            WallpaperPicker.spamTest(perSecond, seconds);
            return WallpaperPicker.describe();
        }
        function status(): string {
            return WallpaperPicker.describe() + " " + Shuffle.describe() + " " + Wallpaper.describe();
        }
        function list(): string {
            return WallpaperPicker.list();
        }
    }

    IpcHandler {
        target: "fondo"

        function poner(path: string, output: string): string {
            Wallpaper.set(path, output);
            return Wallpaper.describe();
        }
        function status(): string {
            return Wallpaper.describe();
        }
    }
}
