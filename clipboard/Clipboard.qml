pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.debug

// Clipboard history (Super+V style), on top of cliphist. The view is
// ClipboardWindow (one layer per monitor, mapped from startup); the IPC,
// ClipboardIpc.
//
//     Clipboard.toggle("")         opens on the focused monitor, or closes
//     Clipboard.choose(-1)         copies the selected one to the clipboard (wl-copy) and closes
//     Clipboard.askWipe()          asks for confirmation to clear everything
//     Clipboard.wipe()            clears (only with the confirmation asked)
//     Clipboard.openMenu(i, x)     the row menu (right click): Pin
//     Clipboard.pin(-1)            pins the selected one; unpin(-1) unpins it
//
// Opening runs `cliphist list` and the panel only appears once the list is
// read (a few ms): the entry never shows an old list that changes mid-fade.
// Images are decoded with `cliphist decode` to a temp file in a separate
// process and fade in when loaded. Choosing does NOT paste: it leaves the
// entry in the clipboard.
//
// Pins (Ferox's request 2026-10-10) belong to the shell, not to cliphist: when
// pinning, the content is copied to `pinDir` (one file per pin plus the
// pins.json index), so they survive history rotation, "Clear all", and a shell
// restart. They always go on top, in the order they were pinned, and the
// history copy of the same entry is not repeated below.
//
// cliphist's database is the usual one; a test instance points it elsewhere
// with CLIPHIST_DB_PATH (run.sh), which the child processes inherit.
Singleton {
    id: root

    property bool open: false
    // Asked to open; waiting for the list.
    property bool loading: false
    // Monitor where it is (or was) open; kept on close so the output shows there.
    property string screenName: ""
    property string query: ""
    property int selected: 0
    // First visible row, in rows (the view takes it to pixels with a spring).
    property real offset: 0
    // The panel's "Clear everything?" is on screen.
    property bool confirmingWipe: false

    // Entries read from cliphist, newest to oldest.
    readonly property int limit: 50
    readonly property int visibleRows: 7
    readonly property int wheelRows: 3
    // Width of the preview asked from cliphist (characters): enough for the
    // two lines of a row.
    readonly property int previewWidth: 200
    // Text with no spaces, at least this long, with letters and digits, counts
    // as a secret (token, key) and is not shown in full.
    readonly property int secretMinLength: 24
    readonly property int secretShown: 4

    // { id, preview, kind: "text" | "image" | "secret", ext, size, w, h, masked, haystack }
    // The history without the entries that are already pinned.
    property var entries: []
    // What is shown: the matching pins, and the history below.
    property var results: []
    // What cliphist returned, pins not removed.
    property var _raw: []

    // Pins: like an entry, plus `pinned`, `key` (= id, starts with "f": does
    // not clash with cliphist ids), `src` (the cliphist id it came from, so it
    // is not repeated in the history) and `file` (its content).
    property var pins: []
    readonly property int total: pins.length + entries.length
    // Pins folder. A test instance points it to /tmp with SHELL_CLIPBOARD_PINS
    // (run.sh).
    readonly property string _pinEnv: Quickshell.env("SHELL_CLIPBOARD_PINS") || Quickshell.env("SHELL_PORTAPAPELES_FIJADAS") // lang-check: no
    readonly property string _dataDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/shell"
    readonly property string pinDir: _pinEnv || (_dataDir + "/clipboard")
    readonly property string _legacyPinDir: _dataDir + "/portapapeles" // lang-check: no
    property bool _pinDirReady: _pinEnv !== ""
    property bool _legacyPinTried: false
    // The menu of a row (right click, or the Menu key on the selected one): its
    // index in `results` (-1 = closed), where the click was (x in the panel;
    // negative = against the right edge) and what it offers.
    property int menuIndex: -1
    property real menuX: -1
    property bool menuPinned: false
    property int pinCount: 0
    property int unpinCount: 0
    readonly property var current: results[selected] ?? null
    readonly property real maxOffset: Math.max(0, results.length - visibleRows)
    // id → path of the already decoded thumbnail.
    property var thumbs: ({})

    readonly property string tmpDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-clipboard"

    // For `status` and the checklist (Debug.spamTargets).
    readonly property string spamName: "clipboard"
    property int opens: 0
    property int outsideClicks: 0
    property int copies: 0
    property string lastCopied: ""
    property string lastError: ""
    property int spamLeft: 0
    property real maxStep: 0
    property bool animating: false
    readonly property bool spamQuiet: !open && !loading && !animating
    property bool shown: false
    onShownChanged: {
        if (shown !== (open || loading)) {
            if (shown)
                show("");
            else
                hide();
        }
    }
    onOpenChanged: shown = open

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    // --- Cycle ----------------------------------------------------------------

    function show(screen: string) {
        if (open || loading)
            return;
        screenName = screen || focusedOutput();
        query = "";
        selected = 0;
        offset = 0;
        confirmingWipe = false;
        lastError = "";
        loading = true;
        lister.running = true;
    }
    function hide() {
        loading = false;
        confirmingWipe = false;
        closeMenu();
        open = false;
    }
    function toggle(screen: string) {
        if (open || loading)
            hide();
        else
            show(screen);
    }

    function _listed(text: string) {
        _raw = Debug.measure("clipboard.read", () => _parse(text));
        _adopt();
        if (_dropping !== "") {
            _dropPin(_dropping);
            _dropping = "";
        }
        _rebuild();
        _decodeThumbs();
        if (!loading)
            return;
        loading = false;
        opens += 1;
        open = true;
    }

    // --- Selection and scroll -------------------------------------------------

    function up() {
        closeMenu();
        if (results.length > 0)
            selected = (selected - 1 + results.length) % results.length;
        _follow();
    }
    function down() {
        closeMenu();
        if (results.length > 0)
            selected = (selected + 1) % results.length;
        _follow();
    }
    function select(i: int) {
        if (results.length === 0)
            return;
        selected = Math.max(0, Math.min(results.length - 1, i));
        _follow();
    }
    function scrollBy(rows: real) {
        scrollTo(offset + rows);
    }
    function wheel(notches: real) {
        scrollBy(-notches * wheelRows);
    }
    function scrollTo(rows: real) {
        offset = Math.max(0, Math.min(maxOffset, rows));
    }
    // The menu hangs off its row: if the list moves, it closes.
    onOffsetChanged: closeMenu()
    function _follow() {
        if (selected < Math.ceil(offset))
            scrollTo(selected);
        else if (selected + 1 > offset + visibleRows)
            scrollTo(selected + 1 - visibleRows);
    }

    // --- Actions --------------------------------------------------------------

    // The selected one (or the one at `index`) to the clipboard, and closes.
    function choose(index: int) {
        const e = results[index >= 0 ? index : selected] ?? null;
        if (!e)
            return;
        if (e.pinned) {
            // An image goes with its type; text is detected by wl-copy, as it is
            // for entries from cliphist.
            copier.command = ["bash", "-c", `if [ -n "$2" ]; then wl-copy -t "$2" < "$1"; else wl-copy < "$1"; fi`, "clipboard", e.file, e.kind === "image" ? `image/${e.ext}` : ""]; // i18n: no
            // cliphist will store it again with another id: the next list keeps
            // it as `src` (_adopt).
            e.adopt = true;
        } else {
            copier.command = ["bash", "-c", `cliphist decode "$1" | wl-copy`, "clipboard", e.id]; // i18n: no
        }
        copier.running = true;
        lastCopied = e.id;
        copies += 1;
        hide();
    }

    function askWipe() {
        closeMenu();
        if (entries.length > 0)
            confirmingWipe = true;
    }
    function cancelWipe() {
        confirmingWipe = false;
    }
    function wipe() {
        if (!confirmingWipe)
            return;
        confirmingWipe = false;
        // Pins stay: they belong to the shell, not to cliphist.
        _raw = [];
        thumbs = {};
        _rebuild();
        wiper.running = true;
    }

    // Esc: first drops the menu or the confirmation, then closes.
    function back() {
        if (menuIndex >= 0)
            closeMenu();
        else if (confirmingWipe)
            cancelWipe();
        else
            hide();
    }
    // Enter: the menu option if it is open, confirms the wipe if it is asking,
    // otherwise copies the selected one.
    function enter() {
        if (menuIndex >= 0)
            menuAct();
        else if (confirmingWipe)
            wipe();
        else
            choose(-1);
    }

    // --- Pins -----------------------------------------------------------------

    // Opens the menu of a row (the selected one with -1) and leaves it selected.
    function openMenu(index: int, x: real) {
        const i = index >= 0 ? index : selected;
        const e = results[i] ?? null;
        if (!open || !e)
            return;
        confirmingWipe = false;
        select(i);
        menuPinned = e.pinned === true;
        menuX = x;
        menuIndex = i;
    }
    function closeMenu() {
        menuIndex = -1;
    }
    function menuAct() {
        const i = menuIndex;
        if (i < 0)
            return;
        if (menuPinned)
            unpin(i);
        else
            pin(i);
    }

    // Pins a history entry: copies its content to `pinDir`, and only once the
    // file is written (a few ms) moves it up; the selection moves with it.
    property var _pinning: null
    function pin(index: int) {
        const e = results[index >= 0 ? index : selected] ?? null;
        closeMenu();
        if (!e || e.pinned || pinner.running)
            return;
        _pinSeq += 1;
        const key = `f${Date.now().toString(36)}${_pinSeq}`;
        _pinning = { key: key, src: e.id, kind: e.kind, preview: e.preview, ext: e.ext, size: e.size, w: e.w, h: e.h };
        pinner.command = ["bash", "-c", `umask 077; mkdir -p "$1" && cliphist decode "$2" > "$3.tmp" && [ -s "$3.tmp" ] && mv "$3.tmp" "$3"`, "clipboard", pinDir, e.id, _pinFile(_pinning)]; // i18n: no
        pinner.running = true;
    }
    property int _pinSeq: 0

    // Unpins: if the history still has it, it goes back to its place; if it
    // already rotated out, it goes back to cliphist as the newest (unpinning
    // deletes nothing).
    property string _dropping: ""
    function unpin(index: int) {
        const e = results[index >= 0 ? index : selected] ?? null;
        closeMenu();
        if (!e || !e.pinned || unpinner.running)
            return;
        const kept = _raw.some(r => _covers(e, r));
        unpinner.command = ["bash", "-c", `if [ "$1" = 1 ]; then cliphist store < "$2" || exit 1; fi; rm -f "$2"`, "clipboard", kept ? "0" : "1", e.file]; // i18n: no
        if (kept) {
            _dropPin(e.key);
            _rebuild();
        } else {
            // Stays on screen until cliphist has it (a few ms): it does not
            // vanish and come back.
            _dropping = e.key;
        }
        unpinCount += 1;
        unpinner.running = true;
    }

    function _pinFile(p: var): string {
        return `${pinDir}/${p.key}.${p.kind === "image" ? p.ext : "txt"}`;
    }
    // A saved pin, as an entry of the list.
    function _pinEntry(p: var): var {
        const secret = p.kind === "secret";
        return {
            id: p.key, key: p.key, pinned: true, src: p.src, kind: p.kind, preview: p.preview, ext: p.ext, size: p.size, w: p.w, h: p.h,
            masked: secret ? p.preview.slice(0, secretShown) + "•".repeat(12) : "",
            haystack: p.kind === "image" ? `imagen ${p.ext} ${p.w}x${p.h}` : p.preview.toLowerCase(), // i18n: no
            file: _pinFile(p), adopt: false
        };
    }
    // Is history entry `e` the pin `p`? By the id it came from, or by the text
    // if the preview has it whole. An image, only by id: two different
    // screenshots give the same preview.
    function _covers(p: var, e: var): bool {
        if (p.kind !== e.kind || p.preview !== e.preview)
            return false;
        return p.src === e.id || (e.kind !== "image" && e.preview.length < previewWidth);
    }
    // A pin that was copied again has a new id in cliphist: it is the newest
    // one with the same preview.
    function _adopt() {
        let changed = false;
        for (const p of pins) {
            if (!p.adopt)
                continue;
            p.adopt = false;
            const e = _raw.find(r => r.kind === p.kind && r.preview === p.preview);
            if (e && e.id !== p.src) {
                p.src = e.id;
                changed = true;
            }
        }
        if (changed)
            _savePins();
    }
    function _dropPin(key: string) {
        pins = pins.filter(p => p.key !== key);
        _savePins();
    }
    function _rebuild() {
        entries = _raw.filter(e => !pins.some(p => _covers(p, e)));
        _search();
    }
    function _savePins() {
        pinFile.setText(JSON.stringify({ pins: pins.map(p => ({ key: p.key, src: p.src, kind: p.kind, preview: p.preview, ext: p.ext, size: p.size, w: p.w, h: p.h })) }, null, 2) + "\n");
    }
    function _loadPins(text: string) {
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            console.warn("clipboard: broken pins file:", e);
            return;
        }
        // lang-check: legacy-start
        const list = Array.isArray(data.pins) ? data.pins : (Array.isArray(data.fijadas) ? data.fijadas : []);
        // lang-check: legacy-end
        pins = list.filter(p => p && typeof p.key === "string" && /^f[a-z0-9]+$/.test(p.key) && typeof p.preview === "string" && ["text", "image", "secret"].indexOf(p.kind) >= 0 && (p.kind !== "image" || /^\w+$/.test(p.ext))).map(p => _pinEntry(p));
        _rebuild();
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    // --- Data -----------------------------------------------------------------

    // A line of `cliphist list` is "<id>\t<preview>"; images come as
    // "[[ binary data 52 KiB png 1920x1080 ]]".
    function _parse(text: string): var {
        const out = [];
        const lines = text.split("\n");
        for (let i = 0; i < lines.length && out.length < limit; i++) {
            const line = lines[i];
            const tab = line.indexOf("\t");
            if (tab <= 0)
                continue;
            const id = line.slice(0, tab);
            const preview = line.slice(tab + 1);
            const img = /^\[\[ binary data (.+) (\w+) (\d+)x(\d+) \]\]$/.exec(preview);
            if (img) {
                out.push({ id: id, preview: preview, kind: "image", size: img[1], ext: img[2], w: Number(img[3]), h: Number(img[4]), masked: "", haystack: `imagen ${img[2]} ${img[3]}x${img[4]}` }); // i18n: no
                continue;
            }
            const secret = _looksSecret(preview);
            out.push({ id: id, preview: preview, kind: secret ? "secret" : "text", size: "", ext: "", w: 0, h: 0, masked: secret ? preview.slice(0, secretShown) + "•".repeat(12) : "", haystack: preview.toLowerCase() });
        }
        return out;
    }
    function _looksSecret(p: string): bool {
        return p.length >= secretMinLength && !/\s/.test(p) && /[A-Za-z]/.test(p) && /\d/.test(p) && !/^[a-z]+:\/\//i.test(p) && !p.startsWith("/") && !p.startsWith("~");
    }

    function _search() {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        const all = pins.concat(entries);
        results = words.length === 0 ? all : Debug.measure("clipboard.search", () => all.filter(e => words.every(w => e.haystack.indexOf(w) >= 0)));
        if (selected >= results.length)
            selected = Math.max(0, results.length - 1);
        scrollTo(offset);
        _follow();
    }
    onQueryChanged: {
        closeMenu();
        selected = 0;
        offset = 0;
        _search();
    }

    function thumbFile(e: var): string {
        return `${tmpDir}/${e.id}-${e.w}x${e.h}.${e.ext}`;
    }
    // Images that have no thumbnail yet, in a single process.
    property bool _decodeAgain: false
    function _decodeThumbs() {
        if (decoder.running) {
            _decodeAgain = true;
            return;
        }
        const args = [];
        for (const e of entries)
            if (e.kind === "image" && !thumbs[e.id])
                args.push(e.id, thumbFile(e));
        if (args.length === 0)
            return;
        decoder.command = ["bash", "-c", `mkdir -p "$1"; shift; while [ $# -gt 1 ]; do id=$1 f=$2; shift 2; { [ -s "$f" ] || { cliphist decode "$id" > "$f.tmp" && mv "$f.tmp" "$f"; }; } && printf '%s\\t%s\\n' "$id" "$f"; done`, "clipboard", tmpDir].concat(args);
        decoder.running = true;
    }

    function describe(): string {
        const c = current;
        return `clipboard=${open ? "on" : (loading ? "loading" : "off")} monitor=${screenName || "-"} focused=${focusedOutput()} entries=${entries.length} pins=${pins.length} menu=${menuIndex >= 0 ? menuIndex + ":" + (menuPinned ? "unpin" : "pin") : "-"} query="${query}" results=${results.length} selected=${selected} first=${offset.toFixed(2)} current=${c ? c.id + ":" + c.kind : "-"} thumbs=${Object.keys(thumbs).length} confirming=${confirmingWipe} animating=${animating} maxStep=${maxStep.toFixed(4)} spam=${spamLeft} opens=${opens} outsideClicks=${outsideClicks} copied=${copies} last=${lastCopied || "-"} pinsAdded=${pinCount} pinsRemoved=${unpinCount} error=${lastError || "-"}`;
    }
    // What is shown for each result (secrets masked; pins marked with "*").
    function list(): string {
        return results.map((e, i) => `${i === selected ? ">" : " "}${e.pinned ? "*" : " "} ${e.id} ${e.kind} ${e.kind === "secret" ? e.masked : e.preview}`).join("\n") || "empty"; // i18n: no
    }

    // --- Processes ------------------------------------------------------------

    Process {
        id: lister
        command: ["cliphist", "-preview-width", String(root.previewWidth), "list"]
        stdout: StdioCollector {
            onStreamFinished: root._listed(text)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                // With no database yet, cliphist says this: the list is empty.
                const t = text.trim();
                if (t !== "" && t.indexOf("please store something first") < 0) { // i18n: no
                    root.lastError = t;
                    console.warn("clipboard: list:", t);
                }
            }
        }
    }
    Process {
        id: copier
        onExited: code => {
            if (code !== 0) {
                root.lastError = `copy exited with code ${code}`; // i18n: no
                console.warn("clipboard:", root.lastError);
            }
        }
    }
    Process {
        id: wiper
        command: ["bash", "-c", `cliphist wipe && rm -rf "$1"`, "clipboard", root.tmpDir]
        onExited: code => {
            if (code !== 0) {
                root.lastError = `wipe exited with code ${code}`; // i18n: no
                console.warn("clipboard:", root.lastError);
                lister.running = true;
            }
        }
    }
    Process {
        id: pinner
        onExited: code => {
            const p = root._pinning;
            root._pinning = null;
            if (!p)
                return;
            if (code !== 0) {
                root.lastError = `pin exited with code ${code}`; // i18n: no
                console.warn("clipboard:", root.lastError);
                return;
            }
            root.pins = root.pins.concat([root._pinEntry(p)]);
            root.pinCount += 1;
            root._savePins();
            root._rebuild();
            const at = root.results.findIndex(r => r.id === p.key);
            if (at >= 0)
                root.select(at);
        }
    }
    Process {
        id: unpinner
        onExited: code => {
            if (root._dropping === "")
                return;
            if (code !== 0) {
                // Could not give it back to cliphist: it stays pinned.
                root._dropping = "";
                root.lastError = `unpin exited with code ${code}`; // i18n: no
                console.warn("clipboard:", root.lastError);
                return;
            }
            lister.running = true;
        }
    }
    Process {
        id: pinMigrator
        command: ["sh", "-c", 'if [ ! -e "$1" ] && [ -d "$2" ]; then mkdir -p "$(dirname "$1")" && cp -a "$2" "$1"; fi', "sh", root.pinDir, root._legacyPinDir] // i18n: no
        running: root._pinEnv === ""
        onExited: root._pinDirReady = true
    }
    FileView {
        id: pinFile
        path: root._pinDirReady ? (root.pinDir + "/pins.json") : ""
        // With no pins yet there is no file: that is not an error.
        printErrors: false
        onLoaded: {
            if (path === "")
                return;
            root._loadPins(text());
        }
        onLoadFailed: error => {
            if (path === "")
                return;
            if (error === FileViewError.FileNotFound && !root._legacyPinTried) {
                root._legacyPinTried = true;
                legacyPinFile.path = root.pinDir + "/fijadas.json"; // lang-check: no
                return;
            }
            if (error !== FileViewError.FileNotFound)
                console.warn("clipboard: could not read pins.json:", FileViewError.toString(error));
        }
        onSaveFailed: error => console.warn("clipboard: could not save pins.json:", FileViewError.toString(error)) // i18n: no
    }
    FileView {
        id: legacyPinFile
        path: ""
        printErrors: false
        onLoaded: {
            if (path === "")
                return;
            root._loadPins(text());
            root._savePins();
        }
        onLoadFailed: error => {
            if (path === "")
                return;
            if (error !== FileViewError.FileNotFound)
                console.warn("clipboard: could not read legacy pins:", FileViewError.toString(error)); // i18n: no
        }
    }
    Process {
        id: decoder
        stdout: SplitParser {
            onRead: line => {
                const tab = line.indexOf("\t");
                if (tab <= 0)
                    return;
                const next = Object.assign({}, root.thumbs);
                next[line.slice(0, tab)] = line.slice(tab + 1);
                root.thumbs = next;
            }
        }
        onExited: {
            if (root._decodeAgain) {
                root._decodeAgain = false;
                root._decodeThumbs();
            }
        }
    }

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            root.toggle(root.screenName);
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }

    Component.onCompleted: Debug.register(root)
}
