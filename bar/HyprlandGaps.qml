pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// The gaps Hyprland leaves between the windows and the screen edge
// (general:gaps_out), read from the compositor at startup and every time
// Hyprland reloads its config (socket2 `configreloaded` event), without
// restarting the shell.
//
// Hyprland adds gaps_out to the exclusive zone the shell reserves, so for the
// gap seen below the element to be the one we want it has to be discounted:
//
//     exclusiveZone: what the element takes + desired gap - HyprlandGaps.top
//
// Also general:border_size (`border`): without reservation, the first window
// starts at gaps_out + border from the edge (`windowsAt`), and the line is
// centered in that strip.
Singleton {
    id: root

    // Until hyprctl answers, how much to reserve is unknown.
    readonly property bool ready: outer.ready
    readonly property int top: outer.top
    readonly property int right: outer.right
    readonly property int bottom: outer.bottom
    readonly property int left: outer.left
    // The window border (general:border_size).
    readonly property int border: borderSize.value
    // How far the strip free of windows reaches, from an edge, without an
    // exclusive zone: the gaps_out of that edge plus the window border.
    function windowsAt(edge: int): int {
        return at(edge) + border;
    }
    // Times Hyprland reloaded the config since the shell started.
    property int reloads: 0

    // Gap of the edge where an element lives: Qt.TopEdge or Qt.BottomEdge.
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
        // Hyprland reloaded while reading: read again when done.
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
                // The "css" value comes as in CSS: "top right bottom left".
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
                console.warn(`hyprctl getoption ${option} exited with code ${code}`);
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

    Process {
        id: borderSize

        property int value: 1
        property bool stale: false

        function reload() {
            if (running)
                stale = true;
            else
                running = true;
        }

        command: ["hyprctl", "getoption", "general:border_size", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: borderSize.value = JSON.parse(text).int ?? 0
        }
        onExited: code => {
            if (code !== 0)
                console.warn(`hyprctl getoption general:border_size exited with code ${code}`);
            if (stale) {
                stale = false;
                running = true;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent) {
            if (event.name !== "configreloaded")
                return;
            root.reloads += 1;
            outer.reload();
            borderSize.reload();
        }
    }
}
