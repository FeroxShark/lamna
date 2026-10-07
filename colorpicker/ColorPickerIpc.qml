import QtQuick
import Quickshell
import Quickshell.Io

// IPC del selector de color. Pensado para un bind en los dotfiles:
//
//     qs -p ~/Proyectos/shell ipc call colorpicker pick
//     ./run.sh ipc call colorpicker avisar "#7AA2F7"    solo el aviso, sin elegir
//     ./run.sh ipc call colorpicker status
Scope {
    IpcHandler {
        target: "colorpicker"

        function pick(): string {
            if (!ColorPicker.pick())
                return "ya está eligiendo";
            return ColorPicker.describe();
        }
        function avisar(hex: string): string {
            ColorPicker.notify(hex);
            return ColorPicker.describe();
        }
        function status(): string {
            return ColorPicker.describe();
        }
    }
}
