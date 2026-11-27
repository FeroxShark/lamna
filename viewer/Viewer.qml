pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Viewer state: the folder of the opened file, which one is shown and the volume.
// The list is built by `viewer-list` (an async Process, never the UI thread) in
// Dolphin's order: last modified first.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    // The file (or folder) it was launched with: passed by the `viewer` script.
    // Changes with `open()`: a new `viewer` reuses this window (like VLC).
    property string start: Quickshell.env("VIEWER_FILE") || Quickshell.env("VISOR_ARCHIVO") || "" // lang-check: no

    readonly property list<string> videoExt: ["mp4", "mkv", "webm", "mov", "m4v", "avi"]
    // What Qt cannot read and gets converted to PNG first (`viewer-convert`).
    readonly property list<string> convertExt: ["avif"]
    // What may carry frames (shown with AnimatedImage).
    readonly property list<string> animatedExt: ["gif", "webp"]

    property var files: start === "" ? [] : [start]
    property int index: 0
    readonly property int total: files.length
    // The file being shown. Not a binding of `files` and `index`: when the list
    // arrives, both change one after the other and the file in between would
    // flash for an instant.
    property string path: start
    property bool _batch: false
    readonly property string name: baseName(path)
    onIndexChanged: _sync()
    onFilesChanged: _sync()
    function _sync() {
        if (_batch)
            return;
        path = index >= 0 && index < files.length ? files[index] : "";
    }
    readonly property bool isVideo: kindOf(path) === "video"

    // Volume (0 to 1) and mute, stored in ~/.config/viewer/volume.
    property real volume: 1
    property bool muted: false

    function baseName(p: string): string {
        return p.substring(p.lastIndexOf("/") + 1);
    }
    function extOf(p: string): string {
        const n = baseName(p);
        const i = n.lastIndexOf(".");
        return i < 0 ? "" : n.substring(i + 1).toLowerCase();
    }
    function kindOf(p: string): string {
        const e = extOf(p);
        if (videoExt.indexOf(e) >= 0)
            return "video";
        if (convertExt.indexOf(e) >= 0)
            return "convert";
        if (animatedExt.indexOf(e) >= 0)
            return "animated";
        return p === "" ? "" : "photo";
    }

    // The URL of a local file (with unusual characters escaped).
    function fileUrl(p: string): url {
        return "file://" + p.split("/").map(encodeURIComponent).join("/");
    }

    // Previous/next: circular, past the last one goes back to the first
    // (and vice versa). Home/End use goTo, which does stop at the ends.
    function go(delta: int) {
        if (total > 0)
            index = ((index + delta) % total + total) % total;
    }
    function goTo(i: int) {
        if (total > 0)
            index = Math.max(0, Math.min(total - 1, i));
    }

    function setVolume(v: real) {
        volume = Math.max(0, Math.min(1, v));
        if (volume > 0)
            muted = false;
        _save.restart();
    }
    function toggleMuted() {
        muted = !muted;
        _save.restart();
    }

    // --- Right click menu actions (viewer-actions, async) -------------------

    // The apps that open the menu's file: [{ id, name, icon }].
    property var apps: []
    property string appsFor: ""
    readonly property bool appsLoading: _apps.running
    // The last thing that happened (for the toast and IPC): `ok` and the text.
    signal acted(string action, bool ok, string detalle)

    function action(nombre: string, p: string, extra: string) {
        if (p === "")
            return;
        const cmd = [Quickshell.shellPath("viewer-actions"), nombre];
        if (extra !== "")
            cmd.push(extra);
        cmd.push(p);
        _accionC.createObject(root, { nombre: nombre, archivo: p, command: cmd, running: true });
    }
    function loadApps(p: string) {
        if (p === appsFor)
            return;
        appsFor = p;
        apps = [];
        _apps.running = false;
        _apps.command = [Quickshell.shellPath("viewer-actions"), "apps", p];
        _apps.running = true;
    }
    // Another file in this same window (requested by the `viewer` script over IPC
    // when one is already open): shown right away, its folder arrives later.
    function open(p: string) {
        if (p === "")
            return;
        _batch = true;
        start = p;
        files = [p];
        index = 0;
        _batch = false;
        _sync();
        _listar.running = false;
        _listar.command = ["python3", Quickshell.shellPath("viewer-list"), p];
        _listar.running = true;
    }

    // Drops from the list a file that is gone (trashed) and shows the one
    // that took its place.
    function quitar(p: string) {
        const at = files.indexOf(p);
        if (at < 0)
            return;
        const next = files.slice();
        next.splice(at, 1);
        _batch = true;
        files = next;
        index = Math.min(index > at ? index - 1 : index, Math.max(0, next.length - 1));
        _batch = false;
        _sync();
    }

    Component {
        id: _accionC

        Process {
            property string nombre
            property string archivo

            stderr: StdioCollector {
                id: _err
            }
            onExited: code => {
                const ok = code === 0;
                if (ok && nombre === "papelera")
                    root.quitar(archivo);
                if (!ok)
                    console.warn("viewer-actions", nombre, "falló:", _err.text.trim());
                root.acted(nombre, ok, ok ? "" : _err.text.trim());
                destroy();
            }
        }
    }
    Process {
        id: _apps

        stdout: StdioCollector {
            onStreamFinished: {
                root.apps = text.split("\n").filter(l => l !== "").map(l => {
                    const c = l.split("\t");
                    return { id: c[0], name: c[1] ?? c[0], icon: c[2] ?? "" };
                });
            }
        }
    }

    Process {
        id: _listar

        Component.onCompleted: {
            if (root.start === "")
                return;
            command = ["python3", Quickshell.shellPath("viewer-list"), root.start];
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l !== "");
                if (lines.length === 0)
                    return;
                // The file it was opened with: looked up by name (the incoming
                // path may go through a symlink).
                const want = root.baseName(root.start);
                const at = lines.findIndex(l => root.baseName(l) === want);
                root._batch = true;
                root.files = lines;
                root.index = Math.max(0, at);
                root._batch = false;
                root._sync();
            }
        }
        onExited: code => {
            if (code !== 0)
                console.warn("viewer-list falló, código", code);
        }
    }

    // Stored volume.
    readonly property string _cfgBase: Quickshell.env("XDG_CONFIG_HOME") || (root.home + "/.config")
    readonly property string _volPath: _cfgBase + "/viewer/volume"
    readonly property string _legacyVolPath: _cfgBase + "/visor/volumen" // lang-check: no
    property bool _legacyVolTried: false
    function _parseVolume(text: string) {
        const parts = text.trim().split(/\s+/);
        const v = parseFloat(parts[0]);
        if (!isNaN(v))
            root.volume = Math.max(0, Math.min(1, v));
        // lang-check: legacy-start
        root.muted = parts[1] === "muted" || parts[1] === "mudo";
        // lang-check: legacy-end
    }
    FileView {
        id: volFile

        path: root._volPath
        printErrors: false
        onLoaded: root._parseVolume(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound && !root._legacyVolTried) {
                root._legacyVolTried = true;
                legacyVolFile.path = root._legacyVolPath;
            }
        }
    }
    FileView {
        id: legacyVolFile

        path: ""
        printErrors: false
        onLoaded: {
            if (path !== "")
                root._parseVolume(text());
        }
    }
    Timer {
        id: _save

        interval: 400
        onTriggered: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && printf "%s %s\\n" "$2" "$3" > "$4"', "sh", root._cfgBase + "/viewer", String(root.volume.toFixed(2)), root.muted ? "muted" : "unmuted", root._volPath]) // i18n: no
    }
}
