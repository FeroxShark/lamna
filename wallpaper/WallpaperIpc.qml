import QtQuick
import Quickshell
import Quickshell.Io

// IPC of the wallpaper and the picker:
//
//     qs -p /path/to/this/repo ipc call wallpapers toggle     the picker, on the focused monitor
//     ./run.sh ipc call wallpapers open | close
//     ./run.sh ipc call wallpapers at DP-2                    opens on that monitor
//     ./run.sh ipc call wallpapers next | prev | go N         moves the selection (with preview)
//     ./run.sh ipc call wallpapers enter                      applies to all (Enter)
//     ./run.sh ipc call wallpapers here                       applies only to this monitor (Shift+Enter)
//     ./run.sh ipc call wallpapers esc                        closes and goes back to the previous one
//     ./run.sh ipc call wallpapers rescan                     rereads the directory
//     ./run.sh ipc call wallpapers shuffle 5m|15m|30m|1h|3h|off|status|now   random wallpaper (now = change now)
//     ./run.sh ipc call wallpapers spam 10 3                  10 toggles per second, 3 s
//     ./run.sh ipc call wallpapers status | list
//     ./run.sh ipc call wallpapers accent                     the accent taken from the wallpaper
//     ./run.sh ipc call wallpapers cutout                     the cut-out character (lock clock behind)
//
//     qs -p /path/to/this/repo ipc call wallpaper set PATH [OUTPUT]   same as fondo-poner
//     ./run.sh ipc call wallpaper status
Scope {
    // The random wallpaper has to be alive even if nobody opens the picker (it
    // reads its saved interval and arms the clock at startup), and so does the
    // wallpaper accent (wallpaper/Accent), and the character cutout for the lock
    // screen (wallpaper/Cutout), so it is done before locking.
    Component.onCompleted: {
        Shuffle.describe();
        Accent.describe();
        Cutout.describe();
    }

    IpcHandler {
        id: mainIpc
        target: "wallpapers"

        // The accent taken from the wallpaper (wallpaper/Accent): from which image,
        // which color and whether it is used (Settings → Colors, "Follow wallpaper").
        function accent(): string {
            return Accent.describe();
        }
        // The character cut out of the main monitor's wallpaper (wallpaper/Cutout):
        // whether the lock clock goes behind or in front, and why.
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
