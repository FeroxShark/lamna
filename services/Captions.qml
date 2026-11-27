pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The live captions (the asistente-voz/subtitulos project): what the pill
// needs to show the button and its state. The shell does not manage them:
// the Alt+T script turns them on and off and a user unit serves them
// (`subtitulos.service`, no [Install]: stopped, no process remains), so here
// we only watch and call the script.
//
//     Captions.present     the script exists and can run (laptop: it is not
//                          installed and the button does not appear)
//     Captions.on          the unit is active
//     Captions.toggle()    runs the script (same as Alt+T)
//
// State by events, not polling: while the script exists, a `dbus-monitor`
// watches that unit's changes and each one fires a single
// `systemctl --user is-active` read (with a `settleMs` breather: the change
// arrives in bursts). The script appearing later (it is installed with the
// shell running) is noticed on the next `refresh()`, which the pill calls on
// reveal, at most every `recheckMs`.
// SHELL_CAPTIONS_TOGGLE and SHELL_CAPTIONS_UNIT change the script and the
// unit (a test instance does not touch the real captions).
Singleton {
    id: root

    readonly property string _unitEnv: Quickshell.env("SHELL_CAPTIONS_UNIT") || Quickshell.env("SHELL_SUBTITULOS_UNIT") || "" // lang-check: no
    readonly property string _toggleEnv: Quickshell.env("SHELL_CAPTIONS_TOGGLE") || Quickshell.env("SHELL_SUBTITULOS_TOGGLE") || "" // lang-check: no
    readonly property string unit: _unitEnv || "subtitulos.service"
    readonly property string script: _toggleEnv || (Quickshell.env("HOME") + "/.local/bin/subtitulos-toggle.sh")
    readonly property int settleMs: 120
    readonly property int recheckMs: 30000

    property bool present: false
    property bool on: false

    // The unit's D-Bus path: the dot and hyphen are escaped as in systemd.
    readonly property string unitPath: "/org/freedesktop/systemd1/unit/" + unit.replace(/[^A-Za-z0-9]/g, c => "_" + c.charCodeAt(0).toString(16))

    function toggle() {
        if (!present)
            return;
        Quickshell.execDetached([script]);
    }
    // Look now, without waiting for an event. Without a script it does nothing
    // but check whether it appeared; `force` skips the breather.
    property double _last: 0
    function refresh(force: bool) {
        const now = Date.now();
        if (!force && now - _last < recheckMs)
            return;
        _last = now;
        probe.running = true;
    }
    function describe(): string {
        return `present=${present} active=${on} script=${script} unit=${unit}`;
    }

    Component.onCompleted: refresh(true)

    // "missing" (no script), or whatever systemctl says.
    Process {
        id: probe

        command: ["sh", "-c", "test -x \"$1\" || { echo missing; exit 0; }; systemctl --user is-active \"$2\" 2>/dev/null; true", "sh", root.script, root.unit]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim();
                root.present = s !== "missing";
                root.on = root.present && (s === "active" || s === "activating");
            }
        }
    }
    Timer {
        id: settle

        interval: root.settleMs
        onTriggered: root.refresh(true)
    }
    Process {
        id: watcher

        running: root.present
        command: ["dbus-monitor", "--session", `type='signal',sender='org.freedesktop.systemd1',path='${root.unitPath}'`]
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("PropertiesChanged") >= 0)
                    settle.restart();
            }
        }
    }
}
