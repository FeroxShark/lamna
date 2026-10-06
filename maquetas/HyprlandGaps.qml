pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Los huecos que Hyprland deja entre las ventanas y el borde de la pantalla
// (general:gaps_out), leídos del compositor al arrancar. Hyprland suma estos
// huecos a la zona exclusiva que reserva el shell, así que para que el hueco
// que se ve debajo del elemento sea el que queremos hay que descontarlos.
//
//     exclusiveZone: lo que ocupa el elemento + hueco deseado - HyprlandGaps.top
Singleton {
    id: root

    // Hasta que hyprctl responde no se sabe cuánto reservar.
    property bool ready: false
    property int top: 0
    property int right: 0
    property int bottom: 0
    property int left: 0

    // Hueco del borde donde vive un elemento: Qt.TopEdge o Qt.BottomEdge.
    function at(edge: int): int {
        return edge === Qt.BottomEdge ? bottom : top;
    }

    Process {
        command: ["hyprctl", "getoption", "general:gaps_out", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                // El "css" viene como en CSS: "arriba derecha abajo izquierda".
                const sides = JSON.parse(text).css.trim().split(/\s+/).map(Number);
                root.top = sides[0];
                root.right = sides[1 % sides.length];
                root.bottom = sides[2 % sides.length];
                root.left = sides[3 % sides.length];
                root.ready = true;
            }
        }
        onExited: code => {
            if (code !== 0)
                console.warn(`hyprctl getoption general:gaps_out terminó con código ${code}`);
        }
    }
}
