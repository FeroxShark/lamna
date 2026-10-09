pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray

// Lo que la bandeja (maquetas/Tray) necesita saber de cada ítem y que
// Quickshell no da: si es un AppIndicator de Ayatana y si tiene una ventana
// abierta en Hyprland.
//
// Los AppIndicator (libayatana-appindicator: Spotify, Handy, Fatal Lyrics)
// no implementan Activate: libayatana responde "unknown method" y el click
// izquierdo no hace nada. Se los reconoce por la ruta con que se registran
// en el watcher, /org/ayatana/NotificationItem/<id saneado>, que se lee con
// busctl (asíncrono) cada vez que cambia la lista de ítems.
//
//     Bandeja.isAyatana(item)     es un AppIndicator: Activate no anda
//     Bandeja.windowFor(item)     dirección de su ventana en Hyprland, o ""
Singleton {
    id: root

    // { id saneado: true } de los ítems registrados como AppIndicator.
    property var ayatana: ({})
    property bool _pending: false

    // libayatana arma la ruta con el id cambiando todo lo que no es letra
    // ni número por "_".
    function sanitize(id: string): string {
        return id.replace(/[^A-Za-z0-9]/g, "_");
    }

    function isAyatana(item: SystemTrayItem): bool {
        return !!item && ayatana[sanitize(item.id)] === true;
    }

    // Nombres con los que el ítem se puede llamar como ventana: el título,
    // el id y la primera palabra del id ("spotify-client" da "spotify").
    function _names(item: SystemTrayItem): var {
        const out = [];
        for (const raw of [item.title, item.id, item.id.split(/[-_ .]/)[0]]) {
            const name = (raw ?? "").toLowerCase();
            if (name.length >= 3 && !out.includes(name))
                out.push(name);
        }
        return out;
    }

    // La ventana cuya clase coincide con algún nombre del ítem (sin
    // mayúsculas; de una clase con puntos, como com.discordapp.Discord, vale
    // también el último tramo). Spotify: ítem "spotify", clase "Spotify".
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
                    // Sin watcher o sin busctl: ninguno es Ayatana y el click
                    // izquierdo vuelve a ser activate().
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
