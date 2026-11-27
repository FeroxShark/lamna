pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Random wallpaper: every so often picks at random one of WallpaperPicker.items
// (images and videos, different from the ones set) and applies it to all
// monitors, the same way as Enter in the picker (Wallpaper.set(path, "todos")).
// The interval survives restarts: it lives in ~/.config/fondo/aleatorio
// (Wallpaper.dir), one line with "5m", "15m", "30m", "1h", "3h" or "off", next
// to the files the wallpaper already uses.
//
//     Shuffle.apply("15m")    turns it on with that interval (and saves it)
//     Shuffle.apply("off")    turns it off
//     Shuffle.roll()          changes the wallpaper now, without waiting
//
// If the picker is open the turn is skipped (the wallpaper is not changed under
// your fingers); the next one comes on time.
Singleton {
    id: root

    readonly property var modes: ["5m", "15m", "30m", "1h", "3h", "off"]
    readonly property var durations: ({
            "5m": 5 * 60000,
            "15m": 15 * 60000,
            "30m": 30 * 60000,
            "1h": 60 * 60000,
            "3h": 3 * 60 * 60000
        })

    property string mode: "off"
    readonly property bool active: mode in durations
    // When the next one is due (Date.now() ms), 0 if off.
    property real nextAt: 0

    // For `status`.
    property int rolls: 0
    property string lastName: ""
    property string lastError: ""

    function isMode(m: string): bool {
        return modes.indexOf(m) >= 0;
    }

    // Turns on or off. Returns false if the mode does not exist.
    function apply(m: string): bool {
        if (!isMode(m))
            return false;
        _start(m);
        _save(m);
        return true;
    }

    function _start(m: string) {
        mode = m;
        timer.stop();
        if (active) {
            timer.interval = durations[m];
            nextAt = Date.now() + timer.interval;
            timer.start();
        } else {
            nextAt = 0;
        }
    }

    // Picks and applies one. Returns the path set, or "" if there was nothing to
    // pick from (empty list, a single wallpaper, picker open).
    function roll(): string {
        if (WallpaperPicker.open || WallpaperPicker.count < 2)
            return "";
        const inUse = new Set([Wallpaper.all].concat(Quickshell.screens.map(s => Wallpaper.fileOf(s.name))).map(f => Wallpaper.imageOf(f)));
        const candidates = WallpaperPicker.items.filter(it => !inUse.has(it.path));
        if (candidates.length === 0)
            return "";
        const picked = candidates[Math.floor(Math.random() * candidates.length)];
        Wallpaper.set(picked.path, "todos");
        rolls += 1;
        lastName = picked.name;
        return picked.path;
    }

    function describe(): string {
        const remaining = active ? Math.max(0, Math.round((nextAt - Date.now()) / 1000)) : 0;
        return `shuffle=${mode}${active ? ` next=${remaining}s` : ""} rolls=${rolls} last=${lastName || "-"}${lastError ? " error=" + lastError : ""}`;
    }

    Timer {
        id: timer

        repeat: true
        onTriggered: {
            root.nextAt = Date.now() + interval;
            root.roll();
        }
    }

    // ~/.config/fondo/aleatorio: read at startup and when changed from outside;
    // written with a separate process, without blocking.
    FileView {
        path: Wallpaper.dir + "aleatorio"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = text().trim();
            if (root.isMode(m) && m !== root.mode)
                root._start(m);
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("Shuffle: could not read:", FileViewError.toString(error));
        }
    }

    function _save(m: string) {
        writer.command = ["bash", "-c", 'mkdir -p "$1" && printf "%s\\n" "$2" > "$1/aleatorio"', "aleatorio", Wallpaper.dir, m]; // i18n: no
        writer.running = true;
    }
    Process {
        id: writer

        stderr: StdioCollector {
            onStreamFinished: root.lastError = text.trim()
        }
        onExited: code => {
            if (code !== 0)
                console.warn(`Shuffle: could not save (${code}): ${root.lastError}`);
        }
    }
}
