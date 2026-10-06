pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Los huecos que Hyprland deja entre las ventanas y el borde de la pantalla
// (general:gaps_out), leídos del compositor al arrancar y cada vez que
// Hyprland recarga su config (evento `configreloaded` de socket2), sin
// reiniciar el shell.
//
// Hyprland suma gaps_out a la zona exclusiva que reserva el shell, así que
// para que el hueco que se ve debajo del elemento sea el que queremos hay
// que descontarlo:
//
//     exclusiveZone: lo que ocupa el elemento + hueco deseado - HyprlandGaps.top
Singleton {
    id: root

    // Hasta que hyprctl responde no se sabe cuánto reservar.
    readonly property bool ready: outer.ready
    readonly property int top: outer.top
    readonly property int right: outer.right
    readonly property int bottom: outer.bottom
    readonly property int left: outer.left
    // Veces que Hyprland recargó la config desde que arrancó el shell.
    property int reloads: 0

    // Hueco del borde donde vive un elemento: Qt.TopEdge o Qt.BottomEdge.
    function at(edge: int): int {
        return edge === Qt.BottomEdge ? bottom : top;
    }

    component GapOption: Process {
        id: reader

        required property string option
        property bool ready: false
        property int top: 0
        property int right: 0
        property int bottom: 0
        property int left: 0
        // Hyprland recargó mientras se leía: volver a leer al terminar.
        property bool stale: false

        function reload() {
            if (running)
                stale = true;
            else
                running = true;
        }

        command: ["hyprctl", "getoption", option, "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                // El "css" viene como en CSS: "arriba derecha abajo izquierda".
                const sides = JSON.parse(text).css.trim().split(/\s+/).map(Number);
                reader.top = sides[0];
                reader.right = sides[1 % sides.length];
                reader.bottom = sides[2 % sides.length];
                reader.left = sides[3 % sides.length];
                reader.ready = true;
            }
        }
        onExited: code => {
            if (code !== 0)
                console.warn(`hyprctl getoption ${option} terminó con código ${code}`);
            if (stale) {
                stale = false;
                running = true;
            }
        }
    }

    GapOption {
        id: outer
        option: "general:gaps_out"
    }

    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent) {
            if (event.name !== "configreloaded")
                return;
            root.reloads += 1;
            outer.reload();
        }
    }
}
