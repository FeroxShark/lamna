pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray

// What the tray (maquetas/Tray) needs to know about each item and Quickshell
// does not give: whether it is an Ayatana AppIndicator and whether it has a
// window open in Hyprland.
//
// AppIndicators (libayatana-appindicator: Spotify, Handy, Fatal Lyrics) do
// not implement Activate: libayatana answers "unknown method" and left click
// does nothing. They are recognized by the path they register with on the
// watcher, /org/ayatana/NotificationItem/<sanitized id>, read with busctl
// (async) every time the item list changes.
//
//     Tray.isAyatana(item)     it is an AppIndicator: Activate does not work
//     Tray.windowFor(item)     address of its window in Hyprland, or ""
Singleton {
    id: root

    // { sanitized id: true } of the items registered as AppIndicator.
    property var ayatana: ({})
    property bool _pending: false

    // libayatana builds the path with the id, changing everything that is not a
    // letter or number to "_".
    function sanitize(id: string): string {
        return id.replace(/[^A-Za-z0-9]/g, "_");
    }

    function isAyatana(item: SystemTrayItem): bool {
        return !!item && ayatana[sanitize(item.id)] === true;
    }

    // Names the item may be called as a window: the title, the id and the first
    // word of the id ("spotify-client" gives "spotify").
    function _names(item: SystemTrayItem): var {
        const out = [];
        for (const raw of [item.title, item.id, item.id.split(/[-_ .]/)[0]]) {
            const name = (raw ?? "").toLowerCase();
            if (name.length >= 3 && !out.includes(name))
                out.push(name);
        }
        return out;
    }

    // The window whose class matches some name of the item (case insensitive; for
    // a dotted class, like com.discordapp.Discord, the last segment counts too).
    // Spotify: item "spotify", class "Spotify".
    function windowFor(item: SystemTrayItem): string {
        if (!item)
            return "";
        const names = _names(item);
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            const info = tl.lastIpcObject ?? {};
            const klass = (info.class || info.initialClass || tl.wayland?.appId || "").toLowerCase();
            if (klass === "")
                continue;
            const tail = klass.split(".").pop();
            if (names.includes(klass) || names.includes(tail))
                return tl.address;
        }
        return "";
    }

    function refresh() {
        if (watcher.running) {
            _pending = true;
            return;
        }
        watcher.running = true;
    }

    Component.onCompleted: refresh()
    Connections {
        target: SystemTray.items
        function onValuesChanged() {
            root.refresh();
        }
    }

    Process {
        id: watcher

        command: ["busctl", "--user", "--json=short", "get-property", "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                try {
                    const items = JSON.parse(text).data ?? [];
                    for (const entry of items) {
                        const at = entry.indexOf("/org/ayatana/NotificationItem/");
                        if (at >= 0)
                            out[entry.slice(at).split("/").pop()] = true;
                    }
                } catch (e) {
                    // Without a watcher or busctl: none is Ayatana and left click goes back to
                    // being activate().
                }
                root.ayatana = out;
            }
        }
        onExited: {
            if (root._pending) {
                root._pending = false;
                Qt.callLater(root.refresh);
            }
        }
    }
}
