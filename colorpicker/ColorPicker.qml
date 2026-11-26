pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n

// Selector de color sobre hyprpicker. El IPC es ColorPickerIpc.
//
//     ColorPicker.pick()          lanza hyprpicker; al elegir, copia y avisa
//     ColorPicker.notify("#hex")  solo el aviso (para probar sin elegir)
//     ColorPicker.pickQuiet()     lanza hyprpicker sin copiar ni avisar: el
//                                 color sale solo por `picked` (el acento de
//                                 la Configuración)
//
// `hyprpicker -a -b -f hex` congela la pantalla, deja elegir un píxel, copia el
// hex al portapapeles (él mismo llama a wl-copy) y lo imprime. Todo corre en
// procesos aparte: el shell no espera. Esc en hyprpicker no imprime nada y no
// avisa. El aviso es notify-send con una muestra del color (un SVG en
// $XDG_RUNTIME_DIR/shell-colorpicker) como ícono y el hex en el hint
// `x-shell-color`, para que el servidor de notificaciones del shell, cuando
// exista, pueda dibujar la muestra él mismo.
Singleton {
    id: root

    readonly property bool picking: picker.running
    property string lastColor: ""
    property string lastError: ""
    property int picks: 0
    // La elección en curso no copia ni avisa.
    property bool quiet: false

    // Cada color elegido, copiado o no.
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

    // $1 = hex, $2 = carpeta de las muestras, $3 = título del aviso.
    // i18n: off
    readonly property string notifyScript: 'mkdir -p "$2" && f="$2/${1#\\#}.svg" && '
        + '{ [ -e "$f" ] || printf \'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64">'
        + '<rect width="64" height="64" rx="14" fill="%s"/></svg>\' "$1" > "$f"; } && '
        + 'notify-send -a Shell -i "$f" -h "string:x-shell-color:$1" '
        + '-h string:x-canonical-private-synchronous:colorpicker "$3" "$1"'
    // i18n: on

    Process {
        id: picker

        // Sin -q: hyprpicker imprime el color con el mismo log que -q apaga
        // (Debug::log(NONE)), así que con -q no salía nada y el acento de la
        // Configuración nunca llegaba. -b: sin colores ANSI alrededor del hex.
        command: root.quiet ? ["hyprpicker", "-b", "-f", "hex"] : ["hyprpicker", "-a", "-b", "-f", "hex"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Además del color salen líneas de log ([LOG] ...): vale la
                // última que sea un hex.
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
