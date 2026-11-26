pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n

// Color picker on top of hyprpicker. The IPC is ColorPickerIpc.
//
//     ColorPicker.pick()          runs hyprpicker; on pick, copies and notifies
//     ColorPicker.notify("#hex")  only the notification (to test without picking)
//     ColorPicker.pickQuiet()     runs hyprpicker without copying or notifying: the
//                                 color comes out only through `picked` (the accent
//                                 in Settings)
//
// `hyprpicker -a -b -f hex` freezes the screen, lets you pick a pixel, copies the
// hex to the clipboard (it calls wl-copy itself) and prints it. Everything runs in
// separate processes: the shell doesn't wait. Esc in hyprpicker prints nothing and
// doesn't notify. The notification is notify-send with a swatch of the color (an
// SVG in $XDG_RUNTIME_DIR/shell-colorpicker) as icon and the hex in the
// `x-shell-color` hint, so the shell's notification server, when it exists, can
// draw the swatch itself.
Singleton {
    id: root

    readonly property bool picking: picker.running
    property string lastColor: ""
    property string lastError: ""
    property int picks: 0
    // The current pick neither copies nor notifies.
    property bool quiet: false

    // Each picked color, copied or not.
    signal picked(string hex)

    readonly property string tmpDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-colorpicker"

    function pick(): bool {
        if (picker.running)
            return false;
        lastError = "";
        quiet = false;
        picker.running = true;
        return true;
    }
    function pickQuiet(): bool {
        if (picker.running)
            return false;
        lastError = "";
        quiet = true;
        picker.running = true;
        return true;
    }

    function notify(hex: string): bool {
        if (!/^#[0-9a-fA-F]{6}$/.test(hex)) {
            lastError = `invalid color: ${hex}`; // i18n: no
            return false;
        }
        notifier.command = ["sh", "-c", notifyScript, "sh", hex.toUpperCase(), tmpDir, I18n.tr("Color copied")];
        notifier.startDetached();
        return true;
    }

    function describe(): string {
        return `picking ${picking}  picks ${picks}  last ${lastColor || "-"}  error ${lastError || "-"}`; // i18n: no
    }

    // $1 = hex, $2 = swatch folder, $3 = notification title.
    // i18n: off
    readonly property string notifyScript: 'mkdir -p "$2" && f="$2/${1#\\#}.svg" && '
        + '{ [ -e "$f" ] || printf \'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64">'
        + '<rect width="64" height="64" rx="14" fill="%s"/></svg>\' "$1" > "$f"; } && '
        + 'notify-send -a Shell -i "$f" -h "string:x-shell-color:$1" '
        + '-h string:x-canonical-private-synchronous:colorpicker "$3" "$1"'
    // i18n: on

    Process {
        id: picker

        // No -q: hyprpicker prints the color with the same log that -q turns off
        // (Debug::log(NONE)), so with -q nothing came out and the Settings accent
        // never arrived. -b: no ANSI colors around the hex.
        command: root.quiet ? ["hyprpicker", "-b", "-f", "hex"] : ["hyprpicker", "-a", "-b", "-f", "hex"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Besides the color, log lines come out ([LOG] ...): take the
                // last one that is a hex.
                const lines = text.split("\n").map(l => l.trim()).filter(l => /^#[0-9a-fA-F]{6}$/.test(l));
                const hex = lines.pop() ?? "";
                if (hex === "")
                    return;
                root.lastColor = hex.toUpperCase();
                root.picks++;
                if (!root.quiet)
                    root.notify(hex);
                root.picked(root.lastColor);
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.lastError = `hyprpicker exited with code ${code}`; // i18n: no
                console.warn(root.lastError);
            }
        }
    }

    Process {
        id: notifier
    }
}
