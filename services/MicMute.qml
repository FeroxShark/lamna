pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// ¿El micrófono está muteado? Lo que mira el overlay de mute (mute/: el
// marco de las pantallas y la gota de la pastilla).
//
//     MicMute.muted          el del sistema o el de Discord
//     MicMute.systemMuted    el micrófono por defecto (Audio.micMuted: wpctl, el teclado, el mixer)
//     MicMute.discordMuted   los streams de Discord (vesktop) cortados: el mute propio
//                            de Discord vía `micmute`, y el que pone Handy al dictar
//                            (handy-micmute.py silencia los micrófonos de las demás apps)
//
// El de Discord sale de la misma señal que usa micmute-status: el watch.sh de
// ese indicador, que escucha PipeWire y emite `mic=0|1 sordo=0|1` en cada
// cambio y un latido cada 10 s. Se reusa tal cual (no se duplica la lógica de
// micmute). Con el `mic` de esa línea alcanza: ensordecerse también corta el
// micrófono. Si el script no está, queda el del sistema solo.
Singleton {
    id: root

    readonly property bool systemMuted: Audio.micMuted
    property bool discordMuted: false
    readonly property bool muted: systemMuted || discordMuted

    // Sin latido en `silenceMs` el watcher está vivo pero mudo (le pasó a
    // micmute-status el 2026-09-11): se baja y el tick siguiente lo levanta.
    readonly property int silenceMs: 30000
    readonly property int tickMs: 4000
    property double lastBeat: Date.now()
    readonly property string watcher: Quickshell.env("HOME") + "/.config/quickshell/micmute-status/watch.sh"

    Process {
        id: watch
        running: true
        command: ["bash", "-c", "[ -x \"$1\" ] && exec setpriv --pdeathsig TERM \"$1\"", "micmute-watch", root.watcher]
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/mic=(\d)/);
                if (!m)
                    return;
                root.discordMuted = m[1] === "1";
                root.lastBeat = Date.now();
            }
        }
        onExited: root.discordMuted = false
    }
    Timer {
        interval: root.tickMs
        repeat: true
        running: true
        onTriggered: {
            if (!watch.running) {
                root.lastBeat = Date.now();
                watch.running = true;
            } else if (Date.now() - root.lastBeat > root.silenceMs) {
                watch.running = false;
            }
        }
    }

    function describe(): string {
        return `micmute: ${muted ? "muteado" : "abierto"} (sistema=${systemMuted} discord=${discordMuted})`;
    }
}
