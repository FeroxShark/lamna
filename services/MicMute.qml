pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Is the microphone muted? What the mute overlay watches (mute/: the screen
// frame and the pill's drop).
//
//     MicMute.muted          the system's or Discord's
//     MicMute.systemMuted    the default microphone (Audio.micMuted: wpctl, the keyboard, the mixer)
//     MicMute.discordMuted   the Discord (vesktop) streams cut: Discord's own
//                            mute via `micmute`, and the one Handy sets while
//                            dictating (handy-micmute.py silences the other
//                            apps' microphones)
//
// Discord's comes from the same signal micmute-status uses: that indicator's
// watch.sh, which listens to PipeWire and emits `mic=0|1 sordo=0|1` on every
// change and a heartbeat every 10 s. It is reused as is (micmute's logic is
// not duplicated). The `mic` of that line is enough: deafening also cuts the
// microphone. If the script is missing, only the system one remains.
Singleton {
    id: root

    readonly property bool systemMuted: Audio.micMuted
    property bool discordMuted: false
    readonly property bool muted: systemMuted || discordMuted

    // Without a heartbeat for `silenceMs` the watcher is alive but mute (it
    // happened to micmute-status on 2026-09-11): it is taken down and the next
    // tick brings it up.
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
        return `micmute: ${muted ? "muted" : "open"} (system=${systemMuted} discord=${discordMuted})`;
    }
}
