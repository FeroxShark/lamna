pragma Singleton

import QtQuick
import Quickshell
import qs.i18n
import Quickshell.Io

// Quick timer (Ferox 2026-11-19). Created from the clock popup
// (maquetas/Calendar) or by IPC; while it runs, the pill shows the countdown
// next to the date (maquetas/Clock). On expiry it sends a notification and
// plays the `alarm-clock-elapsed` sound of the system's freedesktop sound
// theme (nothing synthesized).
//
// Only one at a time: creating another replaces the running one. It lives in
// the shell: if the shell reloads, it is lost.
//
//     Countdown.active        it is running
//     Countdown.text          what is left: "14:32", "1:02:10"
//     Countdown.progress      0..1 of the elapsed part
//     Countdown.start("15m")  "90s", "1h30m", "1:30" (min:sec), "15" (minutes)
//     Countdown.stop()
//
//     ./run.sh ipc call timer start 15m | stop | status
Singleton {
    id: root

    readonly property string sound: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"
    // The ceiling (one day): more than that is not a quick timer.
    readonly property int maxSec: 24 * 3600

    property bool active: false
    property real fin: 0
    property int totalSec: 0
    // Re-evaluated every second while it runs.
    property real _now: Date.now()
    readonly property int remainingSec: active ? Math.max(0, Math.ceil((fin - _now) / 1000)) : 0
    readonly property real progress: active && totalSec > 0 ? Math.max(0, Math.min(1, 1 - (fin - _now) / (totalSec * 1000))) : 0
    readonly property string text: active ? format(remainingSec) : ""
    // How long the last one that expired was, for the notification and status.
    property string last: ""

    function format(sec: int): string {
        const h = Math.floor(sec / 3600);
        const m = Math.floor(sec % 3600 / 60);
        const s = sec % 60;
        const ss = String(s).padStart(2, "0");
        return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${ss}` : `${String(m).padStart(2, "0")}:${ss}`;
    }

    // "15m", "90s", "1h30m", "1h", "1:30" (minutes:seconds), "15" (minutes).
    // Returns the seconds, or 0 if not understood.
    function parse(txt: string): int {
        const t = String(txt).trim().toLowerCase().replace(",", ".");
        if (t === "")
            return 0;
        let m = t.match(/^(\d+):(\d{1,2})$/);
        if (m)
            return parseInt(m[1]) * 60 + parseInt(m[2]);
        m = t.match(/^(\d+(?:\.\d+)?)$/);
        if (m)
            return Math.round(parseFloat(m[1]) * 60);
        m = t.match(/^(?:(\d+(?:\.\d+)?)\s*h)?\s*(?:(\d+(?:\.\d+)?)\s*m(?:in)?)?\s*(?:(\d+(?:\.\d+)?)\s*s(?:eg)?)?$/);
        if (!m || (m[1] === undefined && m[2] === undefined && m[3] === undefined))
            return 0;
        return Math.round((parseFloat(m[1] ?? 0) * 3600) + (parseFloat(m[2] ?? 0) * 60) + parseFloat(m[3] ?? 0));
    }

    // Starts (or replaces) with `sec` seconds. Returns whether it could.
    function startSeconds(sec: int): bool {
        if (sec < 1 || sec > maxSec)
            return false;
        _now = Date.now();
        totalSec = sec;
        fin = _now + sec * 1000;
        active = true;
        return true;
    }
    function start(txt: string): bool {
        return startSeconds(parse(txt));
    }
    function stop() {
        active = false;
    }

    function _expire() {
        active = false;
        last = format(totalSec);
        const elapsed = totalSec >= 3600 ? `${Math.round(totalSec / 360) / 10} h` : totalSec >= 60 ? `${Math.round(totalSec / 6) / 10} min` : `${totalSec} s`;
        notifier.exec(["notify-send", "-a", I18n.tr("Timer"), "-u", "normal", I18n.tr("Timer"), I18n.tr("{time} elapsed.", { time: elapsed })]);
        // paplay (libpulse, already a shell dependency); pw-play if it does not work.
        player.exec(["sh", "-c", `paplay "$1" || pw-play "$1"`, "sh", root.sound]);
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active
        onTriggered: {
            root._now = Date.now();
            if (root._now >= root.fin)
                root._expire();
        }
    }
    Process {
        id: notifier
    }
    Process {
        id: player
    }

    IpcHandler {
        id: mainIpc
        target: "timer"

        function start(duration: string): string {
            if (!root.start(duration))
                return `timer: can't parse "${duration}" (15m, 90s, 1h30m, 1:30; up to 24 h)`; // i18n: no
            return root.describe();
        }
        function stop(): string {
            root.stop();
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "temporizador"

        function start(duracion: string): string { return mainIpc.start(duracion); }
        function stop(): string { return mainIpc.stop(); }
        function status(): string { return mainIpc.status(); }
    }
    // lang-check: legacy-end

    function describe(): string {
        return `timer=${active ? `${text} of ${format(totalSec)}` : "off"}${last ? ` last=${last}` : ""}`; // i18n: no
    }
}
