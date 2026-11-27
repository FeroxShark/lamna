import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n
import qs.motion
import qs.services as Services
import qs.theme

// Screenshot selector. Replaces the grim + slurp script in ~/.local/bin/captura.
//
//     ./run.sh ipc call capture start     freezes the screen and opens the selector
//     ./run.sh ipc call capture text       same, but reads the text of the area (OCR)
//     ./run.sh ipc call capture cancel
//     ./run.sh ipc call capture status
//
// On start, one grim per monitor goes to a temp file, and the frozen images are
// shown only once loaded, in one overlay layer per monitor (namespace
// shell-captura), with the dimming fading in animated. Hover over a window (the
// ones on the visible workspaces, from hyprctl clients): the highlight travels
// and resizes with a spring from one to the next; outside the windows the
// highlight is the whole monitor. Click without dragging = that. Drag = a free
// area, with the same highlight following the cursor 1:1. Esc or right click =
// cancel, with the exit faster than the entry.
//
// The capture is cropped from the frozen frame (no new grab), saved to
// ~/Pictures/Screenshots/screenshot_<date>.png and copied to the clipboard with
// wl-copy. If the area crosses monitors it is cropped to the monitor where its
// center is. The screen recording (recording/) uses the same selector through
// pickForRecording(): the chosen area comes out of areaPicked, cropped the same
// way, instead of being saved. And with readText() the crop is not saved: tesseract
// reads it in another process (read-text.sh) and the text goes to the clipboard.
// With the RIGHT click (drag or click on a window) the same happens, and the
// TextWindow also opens next to the zone, with selectable text and "Copy all".
// The left button is the usual screenshot.
//
// The windows are mapped from startup, transparent and without input: opening
// means loading the images and moving springs.
//
// To test without moving the real mouse (global Hyprland coordinates):
//     ./run.sh ipc call capture move X Y      hover
//     ./run.sh ipc call capture press        left button down where it is
//     ./run.sh ipc call capture release         ... and up (no drag = the window)
//     ./run.sh ipc call capture click X Y      move + press + release
//     ./run.sh ipc call capture esc
//     ./run.sh ipc call capture windows       the windows the selector sees
Scope {
    id: root

    // idle → freezing (grim + hyprctl) → loading (images) → active →
    // closing (animated exit) → idle.
    property string state: "idle"
    readonly property bool active: state === "active"
    readonly property bool frozen: state === "loading" || state === "active" || state === "closing"

    // Visible windows: { x, y, width, height, floating, address, title }.
    property var windows: []
    // Monitors: { name, x, y, width, height }.
    property var monitors: []

    // Pointer in global coordinates.
    property real px: 0
    property real py: 0
    property bool pressed: false
    property bool dragging: false
    property real pressX: 0
    property real pressY: 0
    // What the highlight is heading to (global rect).
    property rect target: Qt.rect(0, 0, 0, 0)
    // What the target is: "window", "monitor" or "area".
    property string targetKind: ""

    // What it was opened for: "capture" (crop and save), "text" (crop and read
    // the text with tesseract) or "recording" (the chosen area goes to recording/
    // through areaPicked, only once the layer is gone, so it does not show in the video).
    property string purpose: "capture"
    property var _picked: null
    signal areaPicked(rect r)

    // Where the last capture went, and how it went.
    property string lastFile: ""
    property string lastError: ""
    // The last text read (text mode).
    property string lastText: ""
    // The text popup (right click): "reading" → "done", "empty" or "error".
    // `textRect` is the chosen zone in globals (it starts there) and
    // `textOutput` the monitor where it opens.
    property bool textOpen: false
    property string textState: "reading"
    property rect textRect: Qt.rect(0, 0, 0, 0)
    property string textOutput: ""
    // Whether the reading in progress is the popup's (the IPC `text` does not open it).
    property bool _readerPopup: false
    // Button that was pressed (Qt.LeftButton or Qt.RightButton).
    property int pressedButton: 0
    // Times a window of the selector got a real mouse movement.
    property int hovers: 0

    readonly property string tmpDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-captura"
    readonly property string outDir: Quickshell.env("HOME") + "/Pictures/Screenshots"

    readonly property real dragDistance: Application.styleHints.startDragDistance

    // --- Highlight ------------------------------------------------------------

    // The traveling highlight: a single object, `snappy` spring on its center and
    // its size (all four with the same token). While dragging it follows the
    // cursor 1:1 (shift).
    readonly property rect hole: Qt.rect(cx.value - sw.value / 2, cy.value - sh.value / 2, sw.value, sh.value)
    Spring { id: cx; objectName: "capture.cx"; token: Motion.snappy; precision: 0.05 }
    Spring { id: cy; objectName: "capture.cy"; token: Motion.snappy; precision: 0.05 }
    Spring { id: sw; objectName: "capture.w"; token: Motion.snappy; precision: 0.05 }
    Spring { id: sh; objectName: "capture.h"; token: Motion.snappy; precision: 0.05 }

    // Crossfade of the crop: the window being left stays lit and fades out while
    // the new one lights up, each in its place. This way no edge of the highlight
    // sweeps the content of a window; the traveling highlight alone joins the two.
    // Three slots: with fast hover over several windows the ones fading out
    // coexist; if more are needed the dimmest one is recycled.
    readonly property list<rect> slots: [slot0.rect, slot1.rect, slot2.rect]
    readonly property vector4d lights: Qt.vector4d(_clamp(slot0.value), _clamp(slot1.value), _clamp(slot2.value), 0)
    function _clamp(v: real): real { return Math.max(0, Math.min(1, v)); }
    Spring { id: slot0; objectName: "capture.light0"; property rect rect; token: Motion.snappy; fade: true }
    Spring { id: slot1; objectName: "capture.light1"; property rect rect; token: Motion.snappy; fade: true }
    Spring { id: slot2; objectName: "capture.light2"; property rect rect; token: Motion.snappy; fade: true }
    readonly property list<Spring> _slots: [slot0, slot1, slot2]

    // Corners of the highlight and of the holes: Hyprland's decoration:rounding,
    // read at startup. Same for windows, areas and monitors.
    property real rounding: 0

    // Dimming: fades in with gentle when activated. On close it does not turn off
    // by itself: everything goes together (frozen and dimmed) with `exitFade`.
    readonly property real dim: Math.max(0, Math.min(1, dimSpring.value))
    Spring {
        id: dimSpring
        objectName: "capture.dim"
        token: Motion.gentle
        to: root.active || root.state === "closing" ? 1 : 0
        fade: true
    }
    // Short exit (Ferox, 2026-10-07): a linear fade to 0, no scale, no delay, no curve.
    property real exitFade: 1
    NumberAnimation {
        id: exitAnim
        target: root
        property: "exitFade"
        to: 0
        duration: Motion.quickFade
        easing.type: Easing.Linear
        onFinished: {
            if (root.state === "closing")
                root.state = "idle";
        }
    }
    readonly property bool animating: cx.running || cy.running || sw.running || sh.running || slot0.running || slot1.running || slot2.running || dimSpring.running || exitAnim.running

    onStateChanged: {
        if (state === "idle") {
            const picked = _picked;
            _picked = null;
            if (picked)
                areaPicked(picked);
            dimSpring.jump(0);
            for (const sl of _slots)
                sl.jump(0);
        }
    }

    function _same(a: rect, b: rect): bool {
        return a.x === b.x && a.y === b.y && a.width === b.width && a.height === b.height;
    }
    // Takes the slot of `r` (or gets one) and turns off the others. "" = none.
    function _light(r: rect, kind: string, jump: bool) {
        let chosen = null;
        if (kind !== "area") {
            chosen = _slots.find(sl => sl.to === 1 && _same(sl.rect, r)) ?? null;
            if (!chosen) {
                chosen = _slots.find(sl => sl.to === 0 && sl.value === 0) ?? _slots.reduce((a, b) => b.value < a.value ? b : a);
                chosen.rect = r;
                chosen.jump(0);
            }
        }
        for (const sl of _slots) {
            sl.to = sl === chosen ? 1 : 0;
            if (jump)
                sl.jump(sl.to);
        }
    }
    function _setTarget(r: rect, kind: string) {
        target = r;
        targetKind = kind;
        cx.to = r.x + r.width / 2;
        cy.to = r.y + r.height / 2;
        sw.to = r.width;
        sh.to = r.height;
        _light(r, kind, false);
    }
    function _jumpTarget(r: rect, kind: string) {
        _setTarget(r, kind);
        cx.jump(cx.to);
        cy.jump(cy.to);
        sw.jump(sw.to);
        sh.jump(sh.to);
        _light(r, kind, true);
    }
    // While dragging: the target changes and the value is shifted the same, so the
    // spring still arriving adds no lag (§3.6).
    function _dragTarget(r: rect) {
        cx.shift((r.x + r.width / 2) - (target.x + target.width / 2));
        cy.shift((r.y + r.height / 2) - (target.y + target.height / 2));
        sw.shift(r.width - target.width);
        sh.shift(r.height - target.height);
        _setTarget(r, "area");
    }

    // The window under the point: floating ones first (they are on top), and among
    // the rest the smallest (a nested one or one that peeks out).
    function windowAt(x: real, y: real): var {
        let best = null;
        for (const w of windows) {
            if (x < w.x || y < w.y || x >= w.x + w.width || y >= w.y + w.height)
                continue;
            if (!best || (w.floating && !best.floating) || (w.floating === best.floating && w.width * w.height < best.width * best.height))
                best = w;
        }
        return best;
    }
    function monitorAt(x: real, y: real): var {
        for (const m of monitors)
            if (x >= m.x && y >= m.y && x < m.x + m.width && y < m.y + m.height)
                return m;
        return monitors[0] ?? null;
    }
    function _hoverTarget(x: real, y: real): var {
        const w = windowAt(x, y);
        if (w)
            return { rect: Qt.rect(w.x, w.y, w.width, w.height), kind: "window" };
        const m = monitorAt(x, y);
        if (m)
            return { rect: Qt.rect(m.x, m.y, m.width, m.height), kind: "monitor" };
        return { rect: Qt.rect(x, y, 0, 0), kind: "" };
    }
    function _areaRect(): rect {
        const x0 = Math.min(pressX, px), y0 = Math.min(pressY, py);
        const x1 = Math.max(pressX, px), y1 = Math.max(pressY, py);
        return Qt.rect(Math.round(x0), Math.round(y0), Math.round(x1 - x0), Math.round(y1 - y0));
    }

    // --- Input (called by the windows and the test IPC) -----------------------

    function pointerMoved(x: real, y: real) {
        px = x;
        py = y;
        if (!active)
            return;
        if (pressed && !dragging && Math.hypot(x - pressX, y - pressY) >= dragDistance) {
            dragging = true;
            _setTarget(_areaRect(), "area");
            return;
        }
        if (dragging) {
            _dragTarget(_areaRect());
            return;
        }
        const t = _hoverTarget(x, y);
        _setTarget(t.rect, t.kind);
    }
    function pointerPressed(x: real, y: real, button: int) {
        pointerMoved(x, y);
        if (!active)
            return;
        // The right button cancels only when recording: when capturing (or reading
        // text) it picks just like the left one, and what comes out is the zone's text.
        if (button === Qt.RightButton && purpose === "recording") {
            cancel();
            return;
        }
        // While one button is down, the other does not count.
        if (pressed)
            return;
        pressedButton = button;
        pressed = true;
        pressX = x;
        pressY = y;
    }
    function pointerReleased(x: real, y: real, button: int) {
        if (!pressed || button !== pressedButton)
            return;
        pointerMoved(x, y);
        pressed = false;
        if (!active)
            return;
        const r = dragging ? _areaRect() : target;
        dragging = false;
        if (r.width < 1 || r.height < 1) {
            // A drag of nothing: it stays open, the highlight goes back to hover.
            const t = _hoverTarget(x, y);
            _setTarget(t.rect, t.kind);
            return;
        }
        capture(r, button === Qt.RightButton && purpose === "capture" ? "popup" : purpose);
    }

    // --- Cycle ----------------------------------------------------------------

    function start(): string {
        return _startFor("capture");
    }
    // The same selector, to pick the area of a recording.
    function pickForRecording(): string {
        return _startFor("recording");
    }
    // The same selector, to read the text of what is picked (tesseract).
    function readText(): string {
        // The reader is a single process: while it reads, another one does not open.
        if (reader.running)
            return describe();
        return _startFor("text");
    }
    function _startFor(what: string): string {
        if (state !== "idle")
            return describe();
        // A text popup that is open goes away: the selector is what follows.
        closeText();
        purpose = what;
        _picked = null;
        lastError = "";
        state = "freezing";
        pending = Quickshell.screens.length + 4;
        clientsProc.running = true;
        monitorsProc.running = true;
        cursorProc.running = true;
        roundingProc.running = true;
        for (const g of grims.instances)
            g.proc.running = true;
        return describe();
    }
    function cancel(): string {
        if (!active)
            return describe();
        _close();
        return describe();
    }
    function _close() {
        pressed = false;
        dragging = false;
        state = "closing";
        exitAnim.restart();
    }

    property int pending: 0
    function _froze() {
        pending -= 1;
        if (pending > 0 || state !== "freezing")
            return;
        state = "loading";
        loaded = 0;
        // The windows load their images and report with imageReady().
    }
    property int loaded: 0
    function imageReady(ok: bool) {
        if (state !== "loading")
            return;
        if (!ok) {
            lastError = "could not load frozen frame"; // i18n: no
            console.warn("capture:", lastError);
            state = "idle";
            return;
        }
        loaded += 1;
        if (loaded < Quickshell.screens.length)
            return;
        // All ready: the highlight starts right where the cursor is, without travelling.
        const t = _hoverTarget(px, py);
        _jumpTarget(t.rect, t.kind);
        // The frozen frames already look right (identical to the screen), but their
        // textures upload on the first render frame. Activate only after that: the
        // dimming does not start in that frame and does not lose frames.
        warmLeft = warmFrames;
        warmer.running = true;
    }
    readonly property int warmFrames: 2
    property int warmLeft: 0
    FrameAnimation {
        id: warmer
        running: false
        onTriggered: {
            root.warmLeft -= 1;
            if (root.warmLeft > 0)
                return;
            running = false;
            if (root.state === "loading") {
                root.exitFade = 1;
                root.state = "active";
            }
        }
    }

    // Crops from the frozen frame of the monitor where the center of the area falls.
    // `what`: what is done with the crop ("popup" = read the text and open the
    // popup; otherwise the selector's `purpose`).
    function capture(r: rect, what: string) {
        const m = monitorAt(r.x + r.width / 2, r.y + r.height / 2);
        if (!m) {
            lastError = "no monitor"; // i18n: no
            _close();
            return;
        }
        const x0 = Math.max(r.x, m.x), y0 = Math.max(r.y, m.y);
        const x1 = Math.min(r.x + r.width, m.x + m.width), y1 = Math.min(r.y + r.height, m.y + m.height);
        if (x1 - x0 < 1 || y1 - y0 < 1) {
            _close();
            return;
        }
        if (what === "recording") {
            _picked = Qt.rect(x0, y0, x1 - x0, y1 - y0);
            _close();
            return;
        }
        // The frozen frame is in physical pixels: with scale != 1 (the laptop, 1.25),
        // cropping with logical ones took a small piece from the top left. The edges
        // are converted to physical and clamped to the monitor.
        const fx0 = Math.max(0, Math.round((x0 - m.x) * m.scale)), fy0 = Math.max(0, Math.round((y0 - m.y) * m.scale));
        const fx1 = Math.min(m.physW, Math.round((x1 - m.x) * m.scale)), fy1 = Math.min(m.physH, Math.round((y1 - m.y) * m.scale));
        const geometry = `${fx1 - fx0}x${fy1 - fy0}+${fx0}+${fy0}`;
        if (what === "text" || what === "popup") {
            // The reader is a single process: if it is still reading, this one is not launched.
            if (reader.running) {
                _close();
                return;
            }
            lastText = "";
            _readerPopup = what === "popup";
            reader.command = [Quickshell.shellPath("capture/read-text.sh"), frozenPath(m.name), geometry, tmpDir].concat(_readerPopup ? ["-q"] : []);
            reader.environment = ({
                    OCR_EMPTY_TITLE: I18n.tr("No text found"),
                    OCR_EMPTY_BODY: I18n.tr("Try a tighter area around the letters."),
                    OCR_COPIED_TITLE: I18n.tr("Text copied")
                });
            reader.running = true;
            if (_readerPopup) {
                textRect = Qt.rect(x0, y0, x1 - x0, y1 - y0);
                textOutput = m.name;
                textState = "reading";
                textOpen = true;
            }
            _close();
            return;
        }
        lastFile = `${outDir}/screenshot_${Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss")}.png`;
        const fileName = lastFile.split("/").pop();
        saver.command = [
            "bash", "-c",
            "set -e; mkdir -p \"$3\"; magick \"$1\" -crop \"$2\" +repage \"$4\"; wl-copy --type image/png < \"$4\"; timeout 3 notify-send -a capture -i \"$4\" \"$5\" \"$6\" 2>/dev/null || true", // i18n: no
            "capture", frozenPath(m.name), geometry, outDir, lastFile,
            I18n.tr("Screenshot saved"),
            I18n.tr("{file} · copied to clipboard", { file: fileName })
        ];
        saver.running = true;
        _close();
    }

    function frozenPath(output: string): string {
        return `${tmpDir}/${output}.png`;
    }

    function describe(): string {
        return `state=${state} for=${purpose} windows=${windows.length} monitors=${monitors.length} pointer=${Math.round(px)},${Math.round(py)} target=${targetKind}:${target.x},${target.y},${target.width}x${target.height} highlight=${hole.x.toFixed(1)},${hole.y.toFixed(1)},${hole.width.toFixed(1)}x${hole.height.toFixed(1)} radius=${rounding} lights=${lights.x.toFixed(2)},${lights.y.toFixed(2)},${lights.z.toFixed(2)} exit=${exitFade.toFixed(3)} dim=${dim.toFixed(3)} animating=${animating} pressed=${pressed} drag=${dragging} hovers=${hovers} text=${lastText.length} textwindow=${textOpen ? textState : "-"} file=${lastFile || "-"} error=${lastError || "-"}`;
    }

    // --- Processes --------------------------------------------------------------

    Process {
        id: clientsProc
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.windows = _parseClients(text);
                root._froze();
            }
        }
    }
    Process {
        id: monitorsProc
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                root._parseMonitors(text);
                root._froze();
            }
        }
    }
    Process {
        id: cursorProc
        command: ["hyprctl", "-j", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const c = JSON.parse(text);
                    root.px = c.x;
                    root.py = c.y;
                } catch (e) {
                    console.warn("capture: cursorpos:", e);
                }
                root._froze();
            }
        }
    }
    Process {
        id: roundingProc
        command: ["hyprctl", "-j", "getoption", "decoration:rounding"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.rounding = JSON.parse(text).int;
                } catch (e) {
                    console.warn("capture: decoration:rounding:", e);
                }
                root._froze();
            }
        }
    }
    // One grim per monitor, all three at once. -l 1: the fastest to compress; the
    // temp file is overwritten on each capture.
    Variants {
        id: grims
        model: Quickshell.screens

        Scope {
            id: grimScope
            required property ShellScreen modelData
            readonly property alias proc: grimProc

            Process {
                id: grimProc
                command: ["bash", "-c", `mkdir -p "$1" && grim -l 1 -o "$2" "$1/$2.png"`, "capture", root.tmpDir, grimScope.modelData.name]
                onExited: code => {
                    if (code !== 0) {
                        root.lastError = `grim ${grimScope.modelData.name} exited with code ${code}`; // i18n: no
                        console.warn("capture:", root.lastError);
                        root.state = "idle";
                        return;
                    }
                    root._froze();
                }
            }
        }
    }
    Process {
        id: saver
        property string err: ""
        stderr: StdioCollector {
            onStreamFinished: {
                saver.err = text.trim();
                if (saver.err !== "")
                    console.warn("capture: save:", saver.err);
            }
        }
        // Do not fail silently: a missing program (127) or a crop that does not come
        // out is reported with a notification, besides the log.
        onExited: code => {
            if (code !== 0)
                root._failed("save", I18n.tr("Could not save screenshot"), saver.err, code);
        }
    }
    // The "text" mode: crops, reads with tesseract, copies and notifies
    // (read-text.sh). Its output is the text; if it fails, the last line of the
    // error is the sentence that goes into the notification.
    Process {
        id: reader
        property string err: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.lastText = text.trim();
                // If it already failed (onExited), the error wins.
                if (root._readerPopup && root.textState === "reading")
                    root.textState = root.lastText === "" ? "empty" : "done";
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                reader.err = text.trim();
                if (reader.err !== "")
                    console.warn("capture: read text:", reader.err);
            }
        }
        onExited: code => {
            if (code !== 0) {
                if (root._readerPopup)
                    root.textState = "error";
                root._failed("read-text", I18n.tr("Could not read text"), reader.err, code);
            }
        }
    }
    // "Copy all" of the popup (the view runs no commands). wl-copy stays alive
    // serving the clipboard: it is launched detached.
    function copyAllText() {
        if (lastText === "")
            return;
        Quickshell.execDetached(["bash", "-c", "printf '%s' \"$1\" | wl-copy --type text/plain >/dev/null 2>&1", "copy-text", lastText]);
    }
    function closeText(): string {
        textOpen = false;
        return describe();
    }
    // read-text.sh says its own errors in English: translated here. Anything
    // else (magick, wl-copy…) goes as it came.
    function _readerError(line: string): string {
        const langs = line.match(/^Missing tesseract languages\. Install them with: (.+)$/);
        if (langs)
            return I18n.tr("Missing tesseract languages. Install them with: {command}", { command: langs[1] });
        if (/^tesseract could not read/.test(line))
            return I18n.tr("tesseract could not read the crop.");
        return line;
    }
    // A process that exited with an error: to the log and to a notification, with
    // the missing program and its package if that was the cause.
    function _failed(what: string, title: string, err: string, code: int) {
        lastError = `${what} exited with code ${code}`; // i18n: no
        console.warn("capture:", lastError);
        const missing = (err.match(/([\w.-]+): command not found/) || [])[1];
        const pkg = missing ? Services.Dependencies.packageOf(missing) : "";
        const body = missing ? (pkg ? I18n.tr("Missing program {program} (package {pkg}).", { program: missing, pkg: pkg }) : I18n.tr("Missing program {program}.", { program: missing })) : (_readerError(err.split("\n").pop()) || lastError);
        Quickshell.execDetached(["notify-send", "-a", "capture", "-u", "critical", "-i", "dialog-error", title, body]);
    }

    // The visible windows: mapped, not hidden, on the active workspace (or the
    // special one open) of some monitor. The corner radius comes from
    // decoration:rounding. `at` and `size` are already global.
    property var _visibleWorkspaces: []
    function _parseMonitors(text: string) {
        try {
            const ms = JSON.parse(text);
            const ws = [];
            for (const m of ms) {
                ws.push(m.activeWorkspace.id);
                if (m.specialWorkspace && m.specialWorkspace.id !== 0)
                    ws.push(m.specialWorkspace.id);
            }
            _visibleWorkspaces = ws;
            // hyprctl gives the mode in physical pixels (and unrotated if the transform
            // is odd), but x/y, the windows and the pointer are in logical units:
            // width/height are logical (physical / scale), and physW/physH, the size
            // of grim's frozen frame, is physical.
            monitors = ms.map(m => {
                const pw = m.transform % 2 ? m.height : m.width;
                const ph = m.transform % 2 ? m.width : m.height;
                const s = m.scale > 0 ? m.scale : 1;
                return { name: m.name, x: m.x, y: m.y, width: Math.round(pw / s), height: Math.round(ph / s), scale: s, physW: pw, physH: ph };
            });
        } catch (e) {
            console.warn("capture: monitors:", e);
            monitors = [];
        }
        _filterWindows();
    }
    property var _clients: []
    function _parseClients(text: string): var {
        try {
            _clients = JSON.parse(text);
        } catch (e) {
            console.warn("capture: clients:", e);
            _clients = [];
        }
        return _filterWindows();
    }
    function _filterWindows(): var {
        const ws = _visibleWorkspaces;
        windows = _clients.filter(c => c.mapped && !c.hidden && ws.indexOf(c.workspace.id) >= 0).map(c => ({ x: c.at[0], y: c.at[1], width: c.size[0], height: c.size[1], floating: c.floating, address: c.address, title: c.title }));
        return windows;
    }

    // --- Windows ---------------------------------------------------------------

    Variants {
        model: Quickshell.screens

        CaptureWindow {
            required property ShellScreen modelData
            screen: modelData
            capture: root
        }
    }

    Variants {
        model: Quickshell.screens

        TextWindow {
            required property ShellScreen modelData
            screen: modelData
            capture: root
        }
    }

    // --- IPC ----------------------------------------------------------------------

    IpcHandler {
        id: mainIpc
        target: "capture"

        function start(): string {
            return root.start();
        }
        function text(): string {
            return root.readText();
        }
        function cancel(): string {
            return root.cancel();
        }
        function status(): string {
            return root.describe();
        }
        function move(x: real, y: real): string {
            root.pointerMoved(x, y);
            return root.describe();
        }
        function press(): string {
            root.pointerPressed(root.px, root.py, Qt.LeftButton);
            return root.describe();
        }
        function release(): string {
            root.pointerReleased(root.px, root.py, Qt.LeftButton);
            return root.describe();
        }
        function click(x: real, y: real): string {
            root.pointerPressed(x, y, Qt.LeftButton);
            root.pointerReleased(x, y, Qt.LeftButton);
            return root.describe();
        }
        function esc(): string {
            return root.cancel();
        }
        // Test right click: reads the text under X Y.
        function rightclick(x: real, y: real): string {
            root.pointerPressed(x, y, Qt.RightButton);
            root.pointerReleased(x, y, Qt.RightButton);
            return root.describe();
        }
        function rightpress(): string {
            root.pointerPressed(root.px, root.py, Qt.RightButton);
            return root.describe();
        }
        function rightrelease(): string {
            root.pointerReleased(root.px, root.py, Qt.RightButton);
            return root.describe();
        }
        function closetext(): string {
            return root.closeText();
        }
        function copyall(): string {
            root.copyAllText();
            return root.describe();
        }
        function windows(): string {
            return root.windows.map(w => `${w.x},${w.y} ${w.width}x${w.height}${w.floating ? " floating" : ""} ${w.title}`).join("\n") || "none";
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "captura"

        function iniciar(): string { return mainIpc.start(); }
        function texto(): string { return mainIpc.text(); }
        function cancelar(): string { return mainIpc.cancel(); }
        function status(): string { return mainIpc.status(); }
        function mover(x: real, y: real): string { return mainIpc.move(x, y); }
        function apretar(): string { return mainIpc.press(); }
        function soltar(): string { return mainIpc.release(); }
        function click(x: real, y: real): string { return mainIpc.click(x, y); }
        function esc(): string { return mainIpc.esc(); }
        function clickder(x: real, y: real): string { return mainIpc.rightclick(x, y); }
        function apretarder(): string { return mainIpc.rightpress(); }
        function soltarder(): string { return mainIpc.rightrelease(); }
        function cerrartexto(): string { return mainIpc.closetext(); }
        function copiartodo(): string { return mainIpc.copyall(); }
        function ventanas(): string { return mainIpc.windows(); }
    }
    // lang-check: legacy-end
}
