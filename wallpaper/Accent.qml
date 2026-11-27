pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services as Services

// The accent taken from the wallpaper (Ferox 2026-11-10): the dominant color of
// the main monitor's image (for a video, its frame from thumbnails.sh), read in
// another process by wallpaper/accent.py and left in
// Services.Settings.wallAccent. Settings decides whether it is used ("wallpaper"
// mode) and crossfades it. It looks at the file, not the picker previews:
// browsing wallpapers does not change the color until applied. Remembers what
// it already read.
//
//     Accent.source        the image the accent comes from now
//     Accent.describe()    status for the IPC
Singleton {
    id: root

    readonly property string source: {
        const p = Wallpaper.fileOf(Services.Settings.mainScreenName);
        return p ? Wallpaper.imageOf(p) : "";
    }
    property var cache: ({})
    property string lastError: ""
    property int reads: 0
    // A freshly set video may not have its frame yet: retried.
    property int retries: 0

    onSourceChanged: _read()
    Component.onCompleted: _read()

    function _read() {
        if (source === "")
            return;
        if (source in cache) {
            Services.Settings.wallAccent = cache[source];
            return;
        }
        // If a read is in progress, when it ends it sees the change and comes back here.
        if (reader.running)
            return;
        retries = 0;
        reader.exec(["python3", "-I", Quickshell.shellPath("wallpaper/accent.py"), source]);
    }
    function describe(): string {
        return `wallpaper=${source || "-"} accent=${Services.Settings.wallAccent || "-"} mode=${Services.Settings.accentMode} reads=${reads} error=${lastError || "-"}`;
    }

    Process {
        id: reader

        property string target: ""

        onStarted: target = root.source
        stdout: StdioCollector {
            onStreamFinished: {
                const hex = text.trim();
                root.reads++;
                if (Services.Settings.validAccent(hex)) {
                    const c = Object.assign({}, root.cache);
                    c[reader.target] = hex;
                    root.cache = c;
                    root.lastError = "";
                    if (reader.target === root.source)
                        Services.Settings.wallAccent = hex;
                    else
                        root._read();
                } else {
                    root.lastError = `could not read ${reader.target}`; // i18n: no
                    if (root.retries++ < 3)
                        retry.restart();
                }
            }
        }
    }
    Timer {
        id: retry

        interval: 3000
        onTriggered: if (!reader.running) reader.exec(["python3", "-I", Quickshell.shellPath("wallpaper/accent.py"), root.source])
    }
}
