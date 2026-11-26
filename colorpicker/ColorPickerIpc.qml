import QtQuick
import Quickshell
import Quickshell.Io

// IPC del selector de color. Pensado para un bind en los dotfiles:
//
//     qs -p /ruta/a/este/repo ipc call colorpicker pick
//     ./run.sh ipc call colorpicker notify "#7AA2F7"    solo el aviso, sin elegir
//     ./run.sh ipc call colorpicker status
Scope {
    IpcHandler {
        target: "colorpicker"

        function pick(): string {
            if (!ColorPicker.pick())
                return "already picking";
            return ColorPicker.describe();
        }
        function notify(hex: string): string {
            ColorPicker.notify(hex);
            return ColorPicker.describe();
        }
        function status(): string {
            return ColorPicker.describe();
        }
        // lang-check: legacy-start
        function avisar(hex: string): string {
            return notify(hex);
        }
        // lang-check: legacy-end
    }
}
