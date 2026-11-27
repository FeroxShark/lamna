pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.ui
import qs.glass

// The wallpaper: which image goes on each monitor, where it comes from and how
// it is changed. The view is WallpaperWindow (one background layer per monitor,
// only with SHELL_WALLPAPER=1); the picker is WallpaperPicker /
// WallpaperPickerWindow; the IPC, WallpaperIpc.
//
// Format shared with ~/.local/bin/fondo-poner and the stopgap wallpaper
// (fondo.service, ~/.config/quickshell/fondo): the absolute path of the image,
// one line, in ~/.config/fondo/<output>, and ~/.config/fondo/todos for the
// monitors that have none of their own. A per-output file beats `todos`. Here
// they are read with FileView (watchChanges: a change made outside, with
// fondo-poner or the Thunar action, shows too) and written with a separate
// process, without blocking.
//
//     Wallpaper.pathOf("DP-1")           the image that monitor has to show
//     Wallpaper.set(path, "todos")       applies it to all (and deletes their own)
//     Wallpaper.set(path, "DP-1")        only to that monitor
//     Wallpaper.preview("DP-1", path)    shows it there without writing anything
//     Wallpaper.previewAll(path)         shows it on all (what "todos" would do)
//     Wallpaper.clearPreviews()          back to what the files say
Singleton {
    id: root

    // Liquid glass (qs.glass) refracts each monitor's image: with this it also
    // follows the picker previews.
    Component.onCompleted: Glass.wallpaper = root

    // SHELL_WALLPAPER=1: the shell draws the wallpaper (WallpaperWindow). Off while
    // fondo.service runs: the two layers would cover each other.
    readonly property string _wallpaperEnv: Quickshell.env("SHELL_WALLPAPER") || Quickshell.env("SHELL_FONDO") || "" // lang-check: no
    readonly property bool enabled: _wallpaperEnv === "1"
    readonly property string home: Quickshell.env("HOME")
    // SHELL_WALLPAPER_CONFIG: another config directory (a test instance that does
    // not overwrite the real wallpaper).
    readonly property string _configEnv: Quickshell.env("SHELL_WALLPAPER_CONFIG") || Quickshell.env("SHELL_FONDO_CONFIG") || "" // lang-check: no
    readonly property string dir: _configEnv || (home + "/.config/fondo/")
    // Where the picker takes images from (jpg, jpeg, png; no recursion).
    readonly property string _wallpapersDirEnv: Quickshell.env("SHELL_WALLPAPERS_DIR") || Quickshell.env("SHELL_FONDOS_DIR") || "" // lang-check: no
    readonly property string wallpapersDir: _wallpapersDirEnv || (home + "/Pictures/Wallpapers")
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (home + "/.cache")) + "/shell/fondos"

    // What ~/.config/fondo/todos says.
    property string all: ""
    // What ~/.config/fondo/<output> says, per output (written by the readers
    // below).
    property var own: ({})
    // Previews in progress, per output: they beat the files.
    property var previews: ({})
    readonly property bool previewing: Object.keys(previews).length > 0

    // What each WallpaperWindow really draws (written by it): per output,
    // { showing, slots, pending, animating }. For `status`: if `showing` does not
    // match pathOf(output), the view got stuck.
    property var drawn: ({})
    function _setDrawn(output: string, info: var) {
        const d = Object.assign({}, drawn);
        d[output] = info;
        drawn = d;
    }

    // For `status`.
    property int puts: 0
    property string lastPut: ""
    property string lastError: ""

    // If what the files say never gets to match the preview (the process failed,
    // the file could not be read), the preview is dropped anyway after this.
    readonly property int commitTtlMs: 1000

    // Video extensions (the same as wallpaper/thumbnails.sh).
    readonly property list<string> videoExts: ["mp4", "webm", "mkv", "mov", "m4v"]
    function isVideo(path: string): bool {
        const dot = path.lastIndexOf(".");
        return dot > 0 && videoExts.indexOf(path.substring(dot + 1).toLowerCase()) >= 0;
    }
    // What is drawn in a slot for that path: the image itself, or the video frame
    // (the one thumbnails.sh extracts, named after the md5 of the video path)
    // shown while mpvpaper starts and as a fallback.
    function imageOf(path: string): string {
        return isVideo(path) ? cacheDir + "/videos/" + Qt.md5(path) + ".jpg" : path;
    }

    // The image according to the files (no preview).
    function fileOf(output: string): string {
        return own[output] || all;
    }
    // The image that monitor has to show now.
    function pathOf(output: string): string {
        return previews[output] ?? fileOf(output);
    }

    function preview(output: string, path: string) {
        if (previews[output] === path)
            return;
        const p = Object.assign({}, previews);
        p[output] = path;
        previews = p;
    }
    // A preview on every monitor, in a single assignment (one change of
    // `previews`, not one per output). If they already showed it, does nothing.
    function previewAll(path: string) {
        const outs = Quickshell.screens.map(s => s.name);
        if (outs.every(o => previews[o] === path))
            return;
        const p = {};
        for (const o of outs)
            p[o] = path;
        previews = p;
    }
    // Drops the previews of every monitor except that one.
    function clearPreviewsExcept(output: string) {
        if (Object.keys(previews).every(o => o === output))
            return;
        const p = {};
        if (output in previews)
            p[output] = previews[output];
        previews = p;
    }
    function clearPreview(output: string) {
        if (!(output in previews))
            return;
        const p = Object.assign({}, previews);
        delete p[output];
        previews = p;
    }
    function clearPreviews() {
        if (previewing)
            previews = ({});
    }

    // Writes the path to ~/.config/fondo/<output> ("todos" also deletes the
    // per-monitor ones, so it really applies to all). That output's preview is
    // dropped only once the file says the same (see WallpaperWindow), or after
    // commitTtlMs.
    // Emitted on every set, even if the path is the same as before: choosing a
    // failed video again is asking for a retry (WallpaperVideo, Ferox 2026-11-15:
    // installed mpvpaper and the video would not start).
    signal applied(string path, string output)

    function set(path: string, output: string) {
        const dest = output || "todos";
        applied(path, dest);
        queue.push({ path: path, output: dest });
        _next();
    }

    function describe(): string {
        const outs = Quickshell.screens.map(s => {
            const want = pathOf(s.name);
            let t = `${s.name}=${want}${previews[s.name] !== undefined ? "(preview)" : ""}`;
            const d = drawn[s.name];
            if (d) {
                t += ` drawn=${d.showing || "-"}${d.showing !== want ? "(STALE)" : ""} slots=[${d.slots}]`;
                if (d.pending)
                    t += ` pending=${d.pending}`;
                if (d.animating)
                    t += " animating";
            }
            return t;
        });
        return `wallpaper=${enabled ? "shell" : "external"} all=${all} ${outs.join(" ")} writes=${puts} last=${lastPut}${lastError ? " error=" + lastError : ""} video=${WallpaperVideo.describe()}`;
    }

    property var queue: []
    function _next() {
        if (writer.running || queue.length === 0)
            return;
        const job = queue.shift();
        const others = job.output === "todos" ? Quickshell.screens.map(s => s.name) : [];
        // The picker passes a video's still frame (<cache>/videos/<md5>.jpg): the
        // video is written, so that it moves. And every video gets its frame ensured,
        // which is what shows while mpvpaper starts.
        writer.command = ["bash", "-c",
            'set -e; d=$1; p=$(realpath "$2"); s=$3; c=$4; w=$5; shift 5; [ -f "$p" ] || { echo "not found: $p" >&2; exit 2; }; ' +
            'case "$p" in "$c"/videos/*.jpg) k=$(basename "$p" .jpg); for v in "$w"/videos/*; do [ -f "$v" ] && [ "$(printf %s "$v" | md5sum | cut -c1-32)" = "$k" ] && p=$v && break; done;; esac; ' +
            'case "${p,,}" in *.mp4|*.webm|*.mkv|*.mov|*.m4v) f=$c/videos/$(printf %s "$p" | md5sum | cut -c1-32).jpg; mkdir -p "$c/videos"; ' +
            '[ -s "$f" ] || { ffmpeg -loglevel error -y -ss 1 -i "$p" -frames:v 1 -q:v 3 "$f.tmp.jpg" </dev/null || true; [ -s "$f.tmp.jpg" ] || ffmpeg -loglevel error -y -i "$p" -frames:v 1 -q:v 3 "$f.tmp.jpg" </dev/null || true; [ ! -s "$f.tmp.jpg" ] || mv -f "$f.tmp.jpg" "$f"; };; esac; ' + // i18n: no
            'mkdir -p "$d"; printf "%s\\n" "$p" > "$d/$s"; for o; do rm -f "$d/$o"; done', // i18n: no
            "wallpaper", dir, job.path, job.output, cacheDir, wallpapersDir].concat(others);
        lastPut = `${job.output}: ${job.path}`;
        writer.running = true;
    }

    property Process writer: Process {
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.lastError = text.trim();
            }
        }
        onExited: code => {
            if (code === 0) {
                root.puts += 1;
                root.lastError = "";
                root.commitTimer.restart();
            } else {
                console.warn(`Wallpaper: could not write (${code}): ${root.lastError}`);
                root.clearPreviews();
            }
            root._next();
        }
    }
    property Timer commitTimer: Timer {
        interval: root.commitTtlMs
        onTriggered: root.clearPreviews()
    }

    property FileView allFile: FileView {
        path: root.dir + "todos"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.all = text().trim()
        onLoadFailed: error => {
            root.all = "";
            if (error !== FileViewError.FileNotFound)
                console.warn("Wallpaper: could not read todos:", FileViewError.toString(error));
        }
    }

    // One reader per output.
    property Variants readers: Variants {
        model: Quickshell.screens

        FileView {
            required property ShellScreen modelData
            path: root.dir + modelData.name
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: root._setOwn(modelData.name, text().trim())
            onLoadFailed: error => {
                root._setOwn(modelData.name, "");
                if (error !== FileViewError.FileNotFound)
                    console.warn(`Wallpaper: could not read ${modelData.name}:`, FileViewError.toString(error));
            }
        }
    }
    function _setOwn(output: string, path: string) {
        if (own[output] === path)
            return;
        const o = Object.assign({}, own);
        o[output] = path;
        own = o;
    }
}
