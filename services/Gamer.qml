pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.motion

// Gamer mode (the `hypr-perf-mode` of ~/Proyectos/modos: no blur, no
// animations, no shadows) and the data the pill shows while it lasts. The
// shell neither turns it on nor off: it detects it.
//
//     Gamer.active                 the pill goes solid (MaquetaA)
//     Gamer.gpuTemp / gpuUse       °C and %, from nvidia-smi
//     Gamer.cpuTemp                °C, from /sys (k10temp, zenpower or coretemp)
//     Gamer.cpuUse                 %, from /proc/stat (between two reads)
//     Gamer.ping                   ms to `pingHost`
//     Gamer.ramUsed / ramPct       GiB and % of memory in use, from /proc/meminfo
//     Gamer.level(key, value)      0 fine, 1 strained, 2 at the limit, -1 no
//                                  data or no state (the color of the number)
//     Gamer.heat(key, value)       0..3 from cold to very hot, -1 no data
//                                  (the background of the temperatures)
//     Gamer.fps                    the game's, if it runs under MangoHud
//     Gamer.viewers                how many pills are showing the data
//
// Detection: hypr-perf-mode leaves its previous state in
// $XDG_RUNTIME_DIR/hypr-perf-mode/previo.lua while it is on. That file is
// watched (inotify, and every `pollMs` in case the folder did not exist yet:
// it is a stat, not a process) and confirmed once with
// `hyprctl getoption decoration:blur:enabled`: a manual `hyprctl reload` with
// the mode on leaves the file but brings the blur back, and there the glass
// looks fine. SHELL_GAMER=1|0 or `ipc call gamer on|off` force it (a test
// instance does not touch Hyprland); `auto` detects again.
//
// The data is only read with the mode on and some pill showing it
// (`viewers`), and `holdMs` more so hovering twice does not relaunch
// anything. Never more than one read every `sampleSec` seconds:
//   - GPU: an `nvidia-smi -l` that stays running (one process, not one per
//     read).
//   - CPU: the sensor's `temp1_input`, a /sys file.
//   - Ping: a `ping -i` that stays running.
//   - RAM: /proc/meminfo (in use = MemTotal - MemAvailable).
//   - Fps: they can only be measured from inside the game, so MangoHud
//     measures them (with an empty HUD: gamer/MangoHud.conf) and leaves them
//     in its log, a CSV in `fpsDir` (tmpfs). `gamer_fps.py` stays running and
//     reports when they change; without a game under MangoHud there is no
//     fps (-1) and the pill does not show them. How to enable it for games:
//     docs/modo-gamer.md.
// A value that has not arrived yet, or was lost, is -1.
Singleton {
    id: root

    readonly property string stateFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hypr-perf-mode/previo.lua"
    readonly property int pollMs: 2000
    // Seconds between reads (nvidia-smi -l, ping -i, the /sys sensor).
    readonly property int sampleSec: 2
    readonly property int holdMs: 10000
    // Provisional (Ferox will see): SHELL_GAMER_PING changes it.
    readonly property string pingHost: Quickshell.env("SHELL_GAMER_PING") || "1.1.1.1"
    // Where MangoHud leaves its log (the `output_folder` of gamer/MangoHud.conf).
    readonly property string fpsDir: Quickshell.env("SHELL_GAMER_FPS_DIR") || "/tmp/shell-fps"
    readonly property string fpsScript: Quickshell.shellPath("services/gamer_fps.py")

    // "auto" (whatever Hyprland says), "on" or "off".
    property string mode: {
        const e = Quickshell.env("SHELL_GAMER");
        return e === "1" ? "on" : e === "0" ? "off" : "auto";
    }
    // The state file exists and is not empty.
    property bool stateOn: false
    // Hyprland confirmed the blur is off.
    property bool blurOff: false
    readonly property bool detected: stateOn && blurOff
    readonly property bool active: mode === "on" || (mode === "auto" && detected)

    // 0 = glass, 1 = gamer mode's solid, by spring. Floor of `solid` for EVERY
    // Surface of the shell (ui/Surface): at 1 none keeps a shader, background
    // texture or HoverHandler.
    readonly property real solid: Math.max(0, Math.min(1, solidFade.value))
    Spring {
        id: solidFade
        objectName: "gamer.solid"
        token: root.active ? Motion.smooth : Motion.smoothExit
        to: root.active ? 1 : 0
        fade: true
    }

    property int viewers: 0
    readonly property bool sampling: active && (viewers > 0 || hold.running)

    property int gpuTemp: -1
    property int gpuUse: -1
    property int cpuTemp: -1
    property int cpuUse: -1
    property real ping: -1
    property int fps: -1
    property real ramUsed: -1
    property int ramPct: -1

    // When a value becomes strained and at the limit (provisional, to be
    // confirmed with Ferox). Fps go the other way: less is worse. GPU and CPU
    // usage have no state: in a game, high usage is normal.
    readonly property var limits: ({
            fps: [60, 30],
            gpuTemp: [75, 85],
            cpuTemp: [85, 95],
            ram: [75, 90],
            ping: [60, 120]
        })
    // Temperatures, from cold to very hot: cold, normal, hot and very hot (the
    // stops of `Theme.gamerHeat`). Provisional.
    readonly property var heatStops: ({
            gpuTemp: [40, 60, 75, 85],
            cpuTemp: [45, 65, 85, 95]
        })
    function heat(kind: string, v: real): real {
        const s = heatStops[kind];
        if (s === undefined || v < 0)
            return -1;
        if (v <= s[0])
            return 0;
        for (let i = 0; i < s.length - 1; i++) {
            if (v <= s[i + 1])
                return i + (v - s[i]) / (s[i + 1] - s[i]);
        }
        return s.length - 1;
    }
    function level(kind: string, v: real): int {
        const l = limits[kind];
        if (l === undefined || v < 0)
            return -1;
        if (l[0] > l[1])
            return v < l[1] ? 2 : v < l[0] ? 1 : 0;
        return v >= l[1] ? 2 : v >= l[0] ? 1 : 0;
    }

    function setMode(name: string): bool {
        if (name !== "auto" && name !== "on" && name !== "off")
            return false;
        mode = name;
        return true;
    }
    // Look now, without waiting for the next glance (`ipc call gamer check`:
    // so hypr-perf-mode can tell when turning on or off).
    function refresh() {
        _tries = 0;
        stateView.reload();
        if (stateOn)
            _askBlur();
    }
    function describe(): string {
        return `active=${active} mode=${mode} file=${stateOn} blurOff=${blurOff} viewers=${viewers} sampling=${sampling} fps=${fps < 0 ? "none" : fps} gpu=${gpuTemp}C/${gpuUse}% cpu=${cpuTemp}C/${cpuUse}% ram=${ramUsed < 0 ? -1 : ramUsed.toFixed(1)}GiB/${ramPct}% ping=${ping < 0 ? -1 : Math.round(ping)}ms host=${pingHost} cpuSensor=${_cpuPath || "none"}`;
    }

    onViewersChanged: {
        if (viewers <= 0)
            hold.restart();
    }
    onSamplingChanged: {
        if (sampling && _cpuPath === "" && !cpuFinder.running && !_cpuSearched)
            cpuFinder.running = true;
        if (sampling && _cpuPath !== "")
            cpuFile.reload();
    }

    // --- Detection ----------------------------------------------------------

    // Times Hyprland was asked since the last file change: the file is written
    // before the config is applied, so the first answer may arrive late. After
    // `_maxTries` we stop insisting (an old file does not launch a hyprctl every
    // two seconds forever).
    property int _tries: 0
    readonly property int _maxTries: 3

    function _setState(on: bool) {
        if (on === stateOn)
            return;
        stateOn = on;
        _tries = 0;
        if (on)
            _askBlur();
        else
            blurOff = false;
    }
    function _askBlur() {
        if (blur.running) {
            blur.stale = true;
            return;
        }
        _tries += 1;
        blur.running = true;
    }

    FileView {
        id: stateView

        path: root.stateFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._setState(text().trim().length > 0)
        onLoadFailed: root._setState(false)
    }
    Timer {
        interval: root.pollMs
        repeat: true
        running: root.mode === "auto"
        onTriggered: {
            stateView.reload();
            if (root.stateOn && !root.blurOff && root._tries < root._maxTries)
                root._askBlur();
        }
    }
    Process {
        id: blur

        property bool stale: false

        command: ["hyprctl", "getoption", "decoration:blur:enabled"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /bool:\s*(\w+)/.exec(text);
                root.blurOff = root.stateOn && m !== null && m[1] === "false";
            }
        }
        onExited: {
            if (!stale)
                return;
            stale = false;
            root._askBlur();
        }
    }
    // Reloading the Hyprland config brings the blur back even if the file stays.
    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent) {
            if (event.name !== "configreloaded" || !root.stateOn)
                return;
            root._tries = 0;
            root._askBlur();
        }
    }

    // --- Data ---------------------------------------------------------------

    Timer {
        id: hold
        interval: root.holdMs
    }
    onActiveChanged: {
        if (active)
            return;
        gpuTemp = -1;
        gpuUse = -1;
        cpuTemp = -1;
        cpuUse = -1;
        _cpuPrev = [];
        ping = -1;
        fps = -1;
        ramUsed = -1;
        ramPct = -1;
    }

    Process {
        id: gpu

        command: ["nvidia-smi", "-i", "0", "--query-gpu=temperature.gpu,utilization.gpu", "--format=csv,noheader,nounits", "-l", String(root.sampleSec)]
        running: root.sampling
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split(",").map(s => parseInt(s.trim(), 10));
                root.gpuTemp = parts.length > 0 && !isNaN(parts[0]) ? parts[0] : -1;
                root.gpuUse = parts.length > 1 && !isNaN(parts[1]) ? parts[1] : -1;
            }
        }
        onExited: {
            root.gpuTemp = -1;
            root.gpuUse = -1;
        }
    }

    // `-O` reports when a reply did not arrive: then the ping is left without a
    // value instead of showing the old one.
    Process {
        id: pinger

        command: ["env", "LC_ALL=C", "ping", "-n", "-O", "-i", String(root.sampleSec), root.pingHost]
        running: root.sampling
        stdout: SplitParser {
            onRead: line => {
                const m = /time=([\d.]+)\s*ms/.exec(line);
                if (m !== null)
                    root.ping = Number(m[1]);
                else if (line.indexOf("no answer") >= 0) // i18n: no
                    root.ping = -1;
            }
        }
        onExited: root.ping = -1
    }

    // The game's fps, from MangoHud's log: a line every time they change, -1
    // when no game is writing.
    Process {
        id: fpsReader

        command: ["python3", root.fpsScript, root.fpsDir, String(root.sampleSec)]
        running: root.sampling
        stdout: SplitParser {
            onRead: line => {
                const v = parseInt(line.trim(), 10);
                root.fps = isNaN(v) || v < 0 ? -1 : v;
            }
        }
        onExited: root.fps = -1
    }

    // The CPU sensor is looked up once (the hwmon number changes between boots,
    // not during the session).
    property string _cpuPath: ""
    property bool _cpuSearched: false
    Process {
        id: cpuFinder

        command: ["sh", "-c", 'for d in /sys/class/hwmon/hwmon*; do case "$(cat "$d/name" 2>/dev/null)" in k10temp|zenpower|coretemp) echo "$d/temp1_input"; break;; esac; done']
        stdout: StdioCollector {
            onStreamFinished: {
                root._cpuSearched = true;
                root._cpuPath = text.trim();
            }
        }
    }
    FileView {
        id: cpuFile

        path: root._cpuPath
        printErrors: false
        onLoaded: {
            const v = parseInt(text().trim(), 10);
            root.cpuTemp = isNaN(v) ? -1 : Math.round(v / 1000);
        }
        onLoadFailed: root.cpuTemp = -1
    }
    Timer {
        interval: root.sampleSec * 1000
        repeat: true
        running: root.sampling && root._cpuPath !== ""
        onTriggered: cpuFile.reload()
    }

    // Memory: what is not available (MemAvailable already counts the cache that
    // can be dropped).
    FileView {
        id: memFile

        path: root.sampling ? "/proc/meminfo" : ""
        printErrors: false
        onLoaded: {
            const t = text();
            const total = /MemTotal:\s+(\d+)/.exec(t);
            const avail = /MemAvailable:\s+(\d+)/.exec(t);
            if (total === null || avail === null || Number(total[1]) <= 0) {
                root.ramUsed = -1;
                root.ramPct = -1;
                return;
            }
            const used = Number(total[1]) - Number(avail[1]);
            root.ramUsed = used / 1048576;
            root.ramPct = Math.round(used * 100 / Number(total[1]));
        }
        onLoadFailed: {
            root.ramUsed = -1;
            root.ramPct = -1;
        }
    }
    Timer {
        interval: root.sampleSec * 1000
        repeat: true
        triggeredOnStart: true
        running: root.sampling
        onTriggered: {
            memFile.reload();
            statFile.reload();
        }
    }

    // CPU usage: the first line of /proc/stat (accumulated times) against the
    // previous read; the first one gives no number.
    property var _cpuPrev: []
    FileView {
        id: statFile

        path: root.sampling ? "/proc/stat" : ""
        printErrors: false
        onLoaded: {
            const line = text().split("\n", 1)[0];
            const t = line.trim().split(/\s+/).slice(1).map(Number);
            if (t.length < 4 || t.some(isNaN)) {
                root.cpuUse = -1;
                return;
            }
            // idle + iowait
            const idle = t[3] + (t[4] ?? 0);
            const total = t.slice(0, 8).reduce((a, b) => a + b, 0);
            const prev = root._cpuPrev;
            root._cpuPrev = [idle, total];
            if (prev.length === 2 && total > prev[1])
                root.cpuUse = Math.max(0, Math.min(100, Math.round(100 * (1 - (idle - prev[0]) / (total - prev[1])))));
        }
        onLoadFailed: root.cpuUse = -1
    }
}
