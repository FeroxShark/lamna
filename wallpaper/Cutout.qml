pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.services as Services

// The wallpaper's character, cut out, for the lock screen (Ferox 2026-11-15,
// direction A "Depth"): the giant lock clock goes behind the character.
// wallpaper/cutout.py extracts the mask in another process (rembg on the CPU,
// with nice, ~1.5 s per wallpaper, once: it stays in the cache) and measures how
// much of the clock it would cover. It looks at the main monitor's wallpaper
// (the one with the lock field), only if it is an image: with a video the clock
// goes in front. Without rembg installed (wallpaper/cutout-install.sh) it does
// nothing and the clock goes in front.
//
//     Cutout.mask(path, w, h)    the mask (PNG with alpha, at the size Qt loads
//                                the wallpaper) if the clock goes behind; "" if
//                                it goes in front
//     Cutout.light(path, w, h)   how bright the wallpaper is behind the visible
//                                digits (0..1), or -1 if unknown: decides the
//                                clock color
//     Cutout.describe()          status for the IPC (wallpapers cutout)
Singleton {
    id: root

    readonly property string source: {
        const p = Wallpaper.fileOf(Services.Settings.mainScreenName);
        return p && !Wallpaper.isVideo(p) ? p : "";
    }
    readonly property ShellScreen screen: Quickshell.screens.find(s => s.name === Services.Settings.mainScreenName) ?? null
    readonly property string size: screen ? `${screen.width}x${screen.height}` : ""
    // Where the clock goes, to measure how much the character covers it: the same
    // tokens LockView uses.
    readonly property string clock: `${Theme.lockHeroTop},${Theme.lockHeroSize},${Theme.lockHeroTracking}`
    // The clock goes behind if the character covers between this and this of the
    // digits: with less it is cutout noise (specks over the clock); with more the
    // time would be unreadable (the box: the character fills the whole frame).
    readonly property real coverMin: 0.03
    readonly property real coverMax: 0.6
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/shell/recorte"

    // "path|WxH" → { mask, cover, subject, light, lightAll } or { missing } or { error }.
    property var entries: ({})
    property string lastError: ""
    property int runs: 0
    property bool unavailable: false

    function mask(path: string, w: int, h: int): string {
        const e = entries[`${path}|${w}x${h}`];
        if (!e || !e.mask)
            return "";
        return e.cover >= coverMin && e.cover <= coverMax ? e.mask : "";
    }
    function light(path: string, w: int, h: int): real {
        const e = entries[`${path}|${w}x${h}`];
        if (!e || e.light === undefined)
            return -1;
        // With the clock behind, what the character covers does not count.
        return mask(path, w, h) !== "" ? e.light : e.lightAll;
    }
    function describe(): string {
        const e = entries[`${source}|${size}`];
        const what = !source ? "no wallpaper (or it is a video)" : !e ? (proc.running ? "cutting" : "pending") : e.missing ? "no rembg (wallpaper/cutout-install.sh)" : e.error ? `error ${e.error}` : `cover=${e.cover} subject=${e.subject} light=${light(source, screen?.width ?? 0, screen?.height ?? 0)} clock=${e.cover >= coverMin && e.cover <= coverMax ? "behind" : "front"}${light(source, screen?.width ?? 0, screen?.height ?? 0) >= Theme.lockInkFrom ? " ink=accent" : ""}`; // i18n: no
        return `cutout wallpaper=${source || "-"} size=${size || "-"} ${what} runs=${runs}`;
    }

    onSourceChanged: _run()
    onSizeChanged: _run()
    onClockChanged: {
        entries = {};
        _run();
    }
    Component.onCompleted: _run()

    function _run() {
        if (source === "" || size === "" || `${source}|${size}` in entries)
            return;
        // If one is running, when it ends it comes back here and sees what is left.
        if (proc.running)
            return;
        runs++;
        proc.exec(["nice", "-n", "19", "python3", "-I", Quickshell.shellPath("wallpaper/cutout.py"), "--size", size, "--clock", clock, "--cache", cacheDir, source]);
    }

    Process {
        id: proc

        property string size: ""
        property string target: ""

        onStarted: {
            size = root.size;
            target = root.source;
        }
        // No answer (it crashed): noted down, so it is not retried in a loop; it tries
        // again on the next wallpaper change.
        onExited: {
            const k = `${target}|${size}`;
            if (!(k in root.entries)) {
                const c = Object.assign({}, root.entries);
                c[k] = { error: "exited with no answer" }; // i18n: no
                root.entries = c;
                root.lastError = c[k].error;
            }
            Qt.callLater(root._run);
        }
        stdout: SplitParser {
            onRead: line => {
                let d;
                try {
                    d = JSON.parse(line);
                } catch (e) {
                    root.lastError = `unexpected line: ${line}`; // i18n: no
                    return;
                }
                if (!d.path)
                    return;
                const c = Object.assign({}, root.entries);
                c[`${d.path}|${proc.size}`] = d;
                root.entries = c;
                root.unavailable = !!d.missing;
                root.lastError = d.error ?? "";
            }
        }
    }
}
