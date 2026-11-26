import QtQuick
import Quickshell
import Quickshell.Io

// Color picker IPC. Meant for a bind in the dotfiles:
//
//     qs -p /path/to/this/repo ipc call colorpicker pick
//     ./run.sh ipc call colorpicker notify "#7AA2F7"    only the notification, no pick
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
