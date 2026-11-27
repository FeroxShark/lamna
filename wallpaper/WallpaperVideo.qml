pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.lock
import qs.services as Services

// Video wallpapers: when a monitor's wallpaper is an .mp4 (Wallpaper.set with
// the video path; the picker does it by itself), an mpvpaper runs on that
// monitor, looping and without audio, with hardware decoding (hwdec=nvdec on
// NVIDIA, vaapi on other GPUs: SHELL_WALLPAPER_HWDEC). One instance per
// monitor; switching to an image kills it.
// Only with SHELL_WALLPAPER=1 (and SHELL_WALLPAPER_VIDEO other than 0).
//
//     WallpaperVideo.readyPath("DP-1")   the video already moving there, or ""
//
// Layers: mpvpaper lives in the background layer and the wallpaper window
// (WallpaperWindow, fondo-shell) in bottom, above it. Until the video has its
// first frame, the window shows the video's still frame (Wallpaper.imageOf);
// once it does (`readyPath`), that slot fades out and lets the video show.
// An incoming image or video crossfades over the old video, and only when the
// new slot covers it completely is the process killed or replaced (one
// instance per monitor: never two mpvpaper at once).
//
// Video → video does not restart mpvpaper: once the new slot covers, a
// `loadfile` through the mpv socket swaps the file (~150 ms to its first
// frame, `playback-restart`); killing and starting again took ~3 s with the
// three monitors. Only the first time (or from an image) is a process started.
//
// Pause (mpv through its socket, `set_property pause`; not mpvpaper -p/-s: its
// auto-stop execv's a holder and that is what left orphan surfaces on the 3090,
// see ~/Proyectos/mpvpaper-guard): the monitor is covered by windows (the union
// of those in the active workspace covers `coverMin` of the monitor, floating
// ones included; or there is a fullscreen one), gamer mode is on or the session
// is locked. It unpauses by itself the other way round. The transparent widgets
// on DP-1 (clock-panel, wave-panel…) are floating and let the wallpaper show:
// they do not count. They are recognized by class or title against a list of
// regular expressions (`ignore`), one per line, in
// `~/.config/fondo/widgets-transparentes` (`Wallpaper.dir`; `#` comments; if
// the file does not exist `defaultIgnore` applies).
//
// Absence (2026-11-23, so that nightloop's local model fits on the GPU): while
// `$XDG_RUNTIME_DIR/idle-mode/activo` exists (idle-mode, with Ferox away)
// mpvpaper is TERMINATED, not just paused: a paused mpv keeps its nvdec
// context and its VRAM. The file is checked every 2 s (FileView + Timer, like
// Gamer) and the cut waits for 4 s of sustained absence (a blink of the file
// touches nothing). The static wallpaper is the video's still frame that
// WallpaperWindow already draws: before killing, the video is hidden
// (`readyPath` goes back to "") and ~0.8 s pass for the frame to cover it, so
// there is no jump to black. Our own process is killed (`proc.running = false`:
// SIGTERM to its PID), never by pattern.
// When the file disappears the video comes back by itself, once, from the start
// (same video, a new instance), but first the `mpvpaper` surfaces of
// `hyprctl layers -j` are counted: with 15 or more (the limit of
// ~/Proyectos/mpvpaper-guard) there is an orphan-surface episode in progress
// and relaunching makes it WORSE, so it waits (retry every 30 s, the still
// frame meanwhile). The guard does not relaunch during the absence because it
// exits early if there is no mpvpaper (`pgrep -x mpvpaper`). Tests:
// wallpaper/tests/run.sh.
//
// Trap: if mpvpaper dies by itself it is not relaunched (a startup loop was
// exactly what leaked surfaces): the still frame stays and `status` says so.
// It is retried once when a wallpaper is chosen for that monitor (even the same
// video: Wallpaper.applied) or when Dependencies sees that mpvpaper is now
// there (Ferox 2026-11-15: installed it with the shell running and the video
// stayed still until a restart). setpriv looks the binary up in PATH on every
// start, so a freshly installed one is found without restarting the shell.
Singleton {
    id: root

    readonly property string _videoEnv: Quickshell.env("SHELL_WALLPAPER_VIDEO") || Quickshell.env("SHELL_FONDO_VIDEO") || "" // lang-check: no
    readonly property bool enabled: Wallpaper.enabled && _videoEnv !== "0"
    // SHELL_MPVPAPER: another path to the binary (a test instance).
    readonly property string bin: Quickshell.env("SHELL_MPVPAPER") || "mpvpaper"
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    // hwdec=nvdec on purpose (not auto): auto picks nvidia-vaapi and mpvpaper
    // aborts inside cuCtxCreate (see ~/Proyectos/fondo-video).
    // gpu-hwdec-interop=cuda: libmpv tries ALL the interops on startup (vaapi
    // opens the nvdec VA-API driver: ~430 ms, then cuda, vdpau, drmprime...) and
    // startup goes from ~820 ms to ~530 ms with only the cuda one.
    // Outside NVIDIA (SHELL_WALLPAPER_HWDEC, chosen by run.sh) the interop is
    // whatever mpv picks for that hwdec.
    readonly property string _hwdecEnv: Quickshell.env("SHELL_WALLPAPER_HWDEC") || Quickshell.env("SHELL_FONDO_HWDEC") || "" // lang-check: no
    readonly property string hwdec: _hwdecEnv || "nvdec"
    readonly property string mpvOptions: "no-audio loop hwdec=" + hwdec + (hwdec === "nvdec" ? " gpu-hwdec-interop=cuda" : "") + " scale=bilinear interpolation=no video-sync=display-resample panscan=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no" // i18n: no
    // Fraction of the monitor covered by windows from which it pauses. Two
    // adjacent windows leave Hyprland's gaps (10 px outside, 5 between them):
    // ~96% for a maximized one.
    readonly property real coverMin: 0.9

    // --- Ferox's absence -----------------------------------------------------
    // The file idle-mode creates. SHELL_WALLPAPER_ABSENT_FILE: another path (tests).
    readonly property string _absentEnv: Quickshell.env("SHELL_WALLPAPER_ABSENT_FILE") || Quickshell.env("SHELL_FONDO_AUSENTE") || "" // lang-check: no
    readonly property string absentFile: _absentEnv || runDir + "/idle-mode/activo"
    // Delays in ms: sustained absence before cutting, hiding the video before
    // killing it, reading the file, retry with an episode in progress.
    // SHELL_WALLPAPER_ABSENCE_MS="a,b,c,d" changes them (tests shorten them).
    readonly property string _absenceMsEnv: Quickshell.env("SHELL_WALLPAPER_ABSENCE_MS") || Quickshell.env("SHELL_FONDO_AUSENCIA_MS") || "" // lang-check: no
    readonly property var delays: {
        const d = [4000, 800, 2000, 30000];
        const e = _absenceMsEnv.split(",").map(x => parseInt(x));
        return d.map((v, i) => e.length === 4 && e[i] >= 0 ? e[i] : v);
    }
    // mpvpaper surfaces from which there is an episode (mpvpaper-guard's LIMITE;
    // normally there is one per monitor).
    readonly property int surfaceLimit: 15
    // The file exists now / has existed for `delays[0]` ms: mpvpaper down.
    property bool absent: false
    property bool cut: false
    // mpvpaper surfaces seen on return (-1: not known yet).
    property int layerCount: -1

    function _setAbsent(on: bool) {
        if (on === absent)
            return;
        absent = on;
        if (on) {
            absenceDelay.restart();
        } else {
            absenceDelay.stop();
            if (cut) {
                cut = false;
                layerCount = -1;
                checkLayers();
            }
        }
    }
    Timer {
        id: absenceDelay
        interval: root.delays[0]
        onTriggered: {
            if (root.absent) {
                root.layerCount = -1;
                root.cut = true;
            }
        }
    }
    FileView {
        id: absentView
        path: root.enabled ? root.absentFile : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._setAbsent(true)
        onLoadFailed: root._setAbsent(false)
    }
    Timer {
        interval: root.delays[2]
        repeat: true
        running: root.enabled
        onTriggered: absentView.reload()
    }

    // Is there an orphan-surface episode? Hyprland is asked on return; if hyprctl
    // does not answer we carry on (the wallpaper is not left still forever over
    // that).
    function checkLayers() {
        if (!layersProc.running)
            layersProc.running = true;
    }
    function _layersReady(text: string) {
        const m = text.match(/"namespace":\s*"mpvpaper"/g);
        const n = m ? m.length : 0;
        if (n >= surfaceLimit) {
            console.warn(`WallpaperVideo: ${n} mpvpaper surfaces (limit ${surfaceLimit}): episode in progress, not relaunching the wallpaper yet`);
            retryTimer.restart();
        }
        layerCount = n;
    }
    Process {
        id: layersProc
        command: ["hyprctl", "layers", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root._layersReady(text)
        }
    }
    Timer {
        id: retryTimer
        interval: root.delays[3]
        onTriggered: {
            root.layerCount = -1;
            root.checkLayers();
        }
    }

    // Which windows do not cover the wallpaper (transparent widgets): regular
    // expressions against the class or the title. By default, the `*-panel` ones
    // from widgets-reactivos (gif-panel, clock-panel, org.quickshell/audio-panel…).
    readonly property var defaultIgnore: ["-panel$"]
    property var ignore: compile(defaultIgnore)
    function compile(lines: var): var {
        const out = [];
        for (const l of lines) {
            try {
                out.push(new RegExp(l));
            } catch (e) {
                console.warn(`WallpaperVideo: invalid expression in widgets-transparentes: ${l}`);
            }
        }
        return out;
    }
    function isWidget(c: var): bool {
        return ignore.some(re => re.test(c.cls) || re.test(c.title));
    }
    FileView {
        path: root.enabled ? Wallpaper.dir + "widgets-transparentes" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.ignore = root.compile(text().split("\n").map(l => l.trim()).filter(l => l !== "" && !l.startsWith("#")))
        onLoadFailed: error => {
            root.ignore = root.compile(root.defaultIgnore);
            if (error !== FileViewError.FileNotFound)
                console.warn("WallpaperVideo: could not read widgets-transparentes:", FileViewError.toString(error));
        }
    }

    // output → path of the video running with its first frame done.
    property var ready: ({})
    function readyPath(output: string): string {
        return ready[output] ?? "";
    }
    function _setReady(output: string, path: string) {
        if ((ready[output] ?? "") === path)
            return;
        const r = Object.assign({}, ready);
        r[output] = path;
        ready = r;
    }

    // For `status`: output → text.
    property var info: ({})
    function _setInfo(output: string, text: string) {
        if (info[output] === text)
            return;
        const i = Object.assign({}, info);
        i[output] = text;
        info = i;
    }
    function describe(): string {
        if (!enabled)
            return "off";
        const outs = Object.keys(info).sort();
        return outs.map(o => `${o}[${info[o]}]`).join(" ") || "-";
    }

    // Which fraction (0..1) of w×h the union of the rectangles covers.
    // Coordinates are compressed and the covered cells added up: a few dozen
    // windows, only when one changes.
    function coverage(rects: var, w: real, h: real): real {
        if (w <= 0 || h <= 0 || !rects || rects.length === 0)
            return 0;
        const xs = [0, w], ys = [0, h];
        const cl = [];
        for (const r of rects) {
            const x0 = Math.max(0, r.x), y0 = Math.max(0, r.y);
            const x1 = Math.min(w, r.x + r.w), y1 = Math.min(h, r.y + r.h);
            if (x1 <= x0 || y1 <= y0)
                continue;
            cl.push([x0, y0, x1, y1]);
            xs.push(x0, x1);
            ys.push(y0, y1);
        }
        xs.sort((a, b) => a - b);
        ys.sort((a, b) => a - b);
        let area = 0;
        for (let i = 0; i + 1 < xs.length; i++) {
            const cw = xs[i + 1] - xs[i];
            if (cw <= 0)
                continue;
            for (let j = 0; j + 1 < ys.length; j++) {
                const ch = ys[j + 1] - ys[j];
                if (ch <= 0)
                    continue;
                const mx = xs[i] + cw / 2, my = ys[j] + ch / 2;
                if (cl.some(c => mx > c[0] && mx < c[2] && my > c[1] && my < c[3]))
                    area += cw * ch;
            }
        }
        return area / (w * h);
    }

    component Player: Scope {
        id: p

        required property ShellScreen modelData
        readonly property string output: modelData.name

        // The video the monitor has to show ("" if it is an image).
        readonly property string wanted: Wallpaper.pathOf(output)
        readonly property string target: Wallpaper.isVideo(wanted) ? wanted : ""
        // What WallpaperWindow really draws, and what is what covers completely.
        readonly property var drawn: Wallpaper.drawn[output]
        readonly property string settledOn: drawn && !drawn.animating && drawn.pending === "" ? drawn.showing : ""

        // What is running (or starting) and whether it made its first frame.
        property string playing: ""
        property bool up: false
        property bool stopping: false
        property string failedFor: ""
        // Absence: the video is already hidden behind the still frame (the death is
        // not visible) and it remains to kill it; and: I stopped because of the
        // absence, so before launching again `root`'s go-ahead is needed (no episode).
        property bool hiding: false
        property bool returning: false
        function canReturn(): bool {
            return !returning || (!root.cut && root.layerCount >= 0 && root.layerCount < root.surfaceLimit);
        }

        // What should be running. A new video starts right away if there was none; if
        // there was one (or an image is coming in over it), it waits for the new slot
        // to cover it. That way the old one does not vanish abruptly.
        function wantNow(): string {
            if (root.cut || !canReturn())
                return "";
            if (target !== "")
                return (playing === "" || settledOn === target) ? target : playing;
            return (playing !== "" && settledOn !== "" && !Wallpaper.isVideo(settledOn)) ? "" : playing;
        }
        Connections {
            target: root
            function onCutChanged() {
                p.reconcile();
            }
            function onLayerCountChanged() {
                p.reconcile();
            }
        }
        onTargetChanged: reconcile()
        onSettledOnChanged: reconcile()
        Component.onCompleted: reconcile()

        // Retry: the one that failed is forgotten and tried again.
        function retry() {
            if (failedFor === "")
                return;
            failedFor = "";
            reconcile();
        }
        Connections {
            target: Wallpaper
            // Only if it is exactly the one that failed: failedFor does not hold back another video.
            function onApplied(path: string, dest: string) {
                if ((dest === "todos" || dest === p.output) && path === p.failedFor)
                    p.retry();
            }
        }
        Connections {
            target: Services.Dependencies
            function onMissingChanged() {
                if (Services.Dependencies.packageOf("mpvpaper") === "")
                    p.retry();
            }
        }

        // Ends this monitor's process (its PID: Process.running = false).
        // Because of the absence, the video is first hidden behind the still frame.
        function halt() {
            stopping = true;
            if (root.cut && up) {
                hiding = true;
                root._setReady(output, "");
                killDelay.restart();
            } else {
                returning = root.cut;
                proc.running = false;
            }
        }
        Timer {
            id: killDelay
            interval: root.delays[1]
            onTriggered: {
                p.returning = true;
                proc.running = false;
            }
        }

        function reconcile() {
            const want = wantNow();
            // The absence ended before killing it: the same process goes on.
            if (hiding && killDelay.running && !root.cut) {
                killDelay.stop();
                hiding = false;
                stopping = false;
                root._setReady(output, up ? playing : "");
                publish();
                return;
            }
            if (proc.running) {
                if (want !== playing && !stopping) {
                    if (want !== "" && ipc.running) {
                        load(want);
                    } else {
                        halt();
                    }
                }
            } else if (want !== "" && failedFor !== want) {
                returning = false;
                playing = want;
                up = false;
                stopping = false;
                proc.command = ["setpriv", "--pdeathsig", "TERM", root.bin, "-o", root.mpvOptions + " input-ipc-server=" + sockPath, output, want];
                proc.running = true;
            }
            publish();
        }

        // Video → video without restarting mpvpaper: starting it costs ~530 ms alone
        // (much more with the three monitors at once) and killing it ~500 ms; a
        // `loadfile` through the mpv socket takes ~100 ms. `loading`: 1 waiting for
        // `file-loaded`, 2 waiting for `playback-restart` (its first frame). A restart
        // with no load in progress is the loop coming round: ignored.
        property int loading: 0
        function load(path: string) {
            playing = path;
            loading = 1;
            up = false;
            send(["loadfile", path, "replace"]);
            publish();
        }
        function onMpvEvent(line: string) {
            if (loading === 1 && line.indexOf('"file-loaded"') >= 0) {
                loading = 2;
            } else if (loading === 2 && line.indexOf('"playback-restart"') >= 0) {
                loading = 0;
                up = true;
            }
        }

        // Is something covering the monitor? Pauses if so.
        // Large floating ones count; the transparent widgets on DP-1 (root.ignore)
        // do not: the wallpaper shows through them.
        readonly property var rects: Services.Clients.of(output).filter(c => c.fullscreen > 0 || !root.isWidget(c))
        readonly property real covered: root.coverage(rects, modelData?.width ?? 0, modelData?.height ?? 0) ?? 0
        readonly property string pauseReason: Services.Gamer.active ? "gamer" : Lock.locked ? "lock" : covered >= root.coverMin ? "covered" : ""
        readonly property bool paused: pauseReason !== ""
        onPausedChanged: sendPause()
        onUpChanged: {
            if (up) {
                if (!ipc.running)
                    ipc.running = true;
                sendPause();
            }
            root._setReady(output, up && !hiding ? playing : "");
            publish();
        }

        function sendPause() {
            if (up)
                send(["set_property", "pause", paused]);
        }

        function publish() {
            let t = target !== "" ? "video" : "image";
            if (root.cut)
                t += " ABSENT";
            else if (returning)
                t += " RETURNING";
            if (playing !== "")
                t += ` mpvpaper=${playing.substring(playing.lastIndexOf("/") + 1)}${up ? " playing" : " starting"}${pauseReason !== "" ? " PAUSE:" + pauseReason : ""}`; // i18n: no
            t += ` covered=${Math.round(covered * 100)}%`;
            if (failedFor !== "")
                t += " FAILED";
            root._setInfo(output, t);
        }
        onPauseReasonChanged: publish()
        onCoveredChanged: publish()

        Process {
            id: proc
            stdout: SplitParser {
                onRead: line => {
                    // The first frame: mpv starts printing "V: 00:00:00".
                    // (With a loadfile in progress the old one keeps printing: does not count.)
                    if (!p.up && p.loading === 0 && /^(\(Paused\) )?(AV|V): /.test(line))
                        p.up = true;
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    if (text.trim() && !p.stopping)
                        console.warn(`WallpaperVideo ${p.output}: ${text.trim().split("\n").slice(-2).join(" | ")}`);
                }
            }
            onExited: (code, status) => {
                if (!p.stopping && root.cut) {
                    // Died during the absence (the guard, someone else): not a failure.
                    p.returning = true;
                } else if (!p.stopping) {
                    console.warn(`WallpaperVideo ${p.output}: mpvpaper exited by itself (${code}); not relaunching`);
                    p.failedFor = p.playing;
                }
                killDelay.stop();
                p.hiding = false;
                p.stopping = false;
                p.playing = "";
                p.loading = 0;
                p.up = false;
                ipc.running = false;
                p.reconcile();
            }
        }

        // The mpv socket (input-ipc-server) with a socat that stays open from the
        // first frame: pause and `loadfile` go through it and the load events come
        // back. (Quickshell.Io.Socket works, but logs PeerClosedError every time
        // mpvpaper dies; socat just ends.)
        readonly property string sockPath: root.runDir + "/shell-fondo-" + output + ".sock"
        function send(cmd: var) {
            if (ipc.running)
                ipc.write(JSON.stringify({ command: cmd }) + "\n");
        }
        Process {
            id: ipc
            command: ["socat", "-", "UNIX-CONNECT:" + p.sockPath]
            stdinEnabled: true
            stdout: SplitParser {
                onRead: line => p.onMpvEvent(line)
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    if (text.trim() && p.up && !p.stopping)
                        console.warn(`WallpaperVideo ${p.output}: mpv socket: ${text.trim()}`);
                }
            }
        }
    }

    Variants {
        model: root.enabled ? Quickshell.screens : []

        Player {}
    }
}
