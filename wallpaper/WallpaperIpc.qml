import QtQuick
import Quickshell
import Quickshell.Io

// IPC del fondo y del selector:
//
//     qs -p /ruta/a/este/repo ipc call wallpapers toggle     el selector, en el monitor enfocado
//     ./run.sh ipc call wallpapers open | close
//     ./run.sh ipc call wallpapers at DP-2                   abre en ese monitor
//     ./run.sh ipc call wallpapers next | prev | go N        mueve la selección (con preview)
//     ./run.sh ipc call wallpapers enter                     aplica a todos (Enter)
//     ./run.sh ipc call wallpapers here                      aplica solo a este monitor (Shift+Enter)
//     ./run.sh ipc call wallpapers esc                       cierra y vuelve al que estaba
//     ./run.sh ipc call wallpapers rescan                    relee el directorio
//     ./run.sh ipc call wallpapers shuffle 5m|15m|30m|1h|3h|off|status|now   fondo aleatorio (now = cambia ahora)
//     ./run.sh ipc call wallpapers spam 10 3                 10 toggles por segundo, 3 s
//     ./run.sh ipc call wallpapers status | list
//     ./run.sh ipc call wallpapers accent                    el acento sacado del fondo
//     ./run.sh ipc call wallpapers cutout                    el personaje recortado (reloj del bloqueo detrás)
//
//     qs -p /ruta/a/este/repo ipc call wallpaper set RUTA [SALIDA]   lo mismo que fondo-poner
//     ./run.sh ipc call wallpaper status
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
        id: mainIpc
        target: "wallpapers"

        // El acento sacado del fondo (fondo/Acento): de qué imagen, qué color
        // y si se usa (Configuración → Colores, "Seguir al fondo").
        function accent(): string {
            return Accent.describe();
        }
        // El personaje recortado del fondo del principal (fondo/Recorte): si
        // el reloj del bloqueo va detrás o adelante, y por qué.
        function cutout(): string {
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
        function at(screen: string): string {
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
        function here(): string {
            WallpaperPicker.apply(true);
            return WallpaperPicker.describe() + " " + Wallpaper.describe();
        }
        function rescan(): string {
            WallpaperPicker.rescan();
            return WallpaperPicker.describe();
        }
        function shuffle(mode: string): string {
            // lang-check: legacy-start
            if (mode === "ya")
                mode = "now";
            // lang-check: legacy-end
            if (mode === "now") {
                const picked = Shuffle.roll();
                return (picked ? "set " + picked : "no candidates") + " " + Shuffle.describe();
            }
            if (mode !== "" && mode !== "status" && !Shuffle.apply(mode))
                return `usage: shuffle <${Shuffle.modes.join("|")}|status|now>`;
            return Shuffle.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>";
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
        id: setIpc
        target: "wallpaper"

        function set(path: string, output: string): string {
            Wallpaper.set(path, output);
            return Wallpaper.describe();
        }
        function status(): string {
            return Wallpaper.describe();
        }
    }
    // lang-check: legacy-start
    // Nombres de antes del renombre.
    IpcHandler {
        target: "fondos"

        function acento(): string {
            return mainIpc.accent();
        }
        function recorte(): string {
            return mainIpc.cutout();
        }
        function en(screen: string): string {
            return mainIpc.at(screen);
        }
        function aqui(): string {
            return mainIpc.here();
        }
        function aleatorio(mode: string): string {
            return mainIpc.shuffle(mode);
        }
        function go(index: int): string {
            return mainIpc.go(index);
        }
        function spam(perSecond: real, seconds: real): string {
            return mainIpc.spam(perSecond, seconds);
        }
        function toggle(): string {
            return mainIpc.toggle();
        }
        function open(): string {
            return mainIpc.open();
        }
        function close(): string {
            return mainIpc.close();
        }
        function esc(): string {
            return mainIpc.esc();
        }
        function next(): string {
            return mainIpc.next();
        }
        function prev(): string {
            return mainIpc.prev();
        }
        function enter(): string {
            return mainIpc.enter();
        }
        function rescan(): string {
            return mainIpc.rescan();
        }
        function status(): string {
            return mainIpc.status();
        }
        function list(): string {
            return mainIpc.list();
        }
    }

    IpcHandler {
        target: "fondo"

        function poner(path: string, output: string): string {
            return setIpc.set(path, output);
        }
        function status(): string {
            return setIpc.status();
        }
    }
    // lang-check: legacy-end
}
