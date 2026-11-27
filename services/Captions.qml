pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Los subtítulos en vivo (el proyecto asistente-voz/subtitulos): lo que la
// pastilla necesita para mostrar el botón y su estado. El shell no los
// maneja: los prende y apaga el script de Alt+T y los sirve una unit de
// usuario (`subtitulos.service`, sin [Install]: parada no queda ningún
// proceso), así que acá solo se mira y se llama al script.
//
//     Subtitulos.present   el script existe y se puede correr (laptop: no
//                          está instalado y el botón no aparece)
//     Subtitulos.on        la unit está activa
//     Subtitulos.toggle()  corre el script (lo mismo que Alt+T)
//
// Estado por eventos, no por polling: mientras el script esté, un
// `dbus-monitor` mira los cambios de esa unit y cada uno dispara una sola
// lectura de `systemctl --user is-active` (con un respiro de `settleMs`: el
// cambio llega en ráfagas). Que el script aparezca después (se instala con
// el shell andando) se nota en el próximo `refresh()`, que la pastilla
// llama al revelarse, a lo sumo cada `recheckMs`.
// SHELL_SUBTITULOS_TOGGLE y SHELL_SUBTITULOS_UNIT cambian el script y la
// unit (una instancia de prueba no toca los subtítulos de verdad).
Singleton {
    id: root

    readonly property string _unitEnv: Quickshell.env("SHELL_CAPTIONS_UNIT") || Quickshell.env("SHELL_SUBTITULOS_UNIT") || "" // lang-check: no
    readonly property string _toggleEnv: Quickshell.env("SHELL_CAPTIONS_TOGGLE") || Quickshell.env("SHELL_SUBTITULOS_TOGGLE") || "" // lang-check: no
    readonly property string unit: _unitEnv || "subtitulos.service"
    readonly property string script: _toggleEnv || (Quickshell.env("HOME") + "/.local/bin/subtitulos-toggle.sh")
    readonly property int settleMs: 120
    readonly property int recheckMs: 30000

    property bool present: false
    property bool on: false

    // El path de la unit en D-Bus: el punto y el guion se escapan como en systemd.
    readonly property string unitPath: "/org/freedesktop/systemd1/unit/" + unit.replace(/[^A-Za-z0-9]/g, c => "_" + c.charCodeAt(0).toString(16))

    function toggle() {
        if (!present)
            return;
        Quickshell.execDetached([script]);
    }
    // Mirar ya, sin esperar un evento. Sin script no hace nada más que ver
    // si apareció; `force` se salta el respiro.
    property double _last: 0
    function refresh(force: bool) {
        const now = Date.now();
        if (!force && now - _last < recheckMs)
            return;
        _last = now;
        probe.running = true;
    }
    function describe(): string {
        return `present=${present} active=${on} script=${script} unit=${unit}`;
    }

    Component.onCompleted: refresh(true)

    // "falta" (sin script), o lo que diga systemctl.
    Process {
        id: probe

        command: ["sh", "-c", "test -x \"$1\" || { echo missing; exit 0; }; systemctl --user is-active \"$2\" 2>/dev/null; true", "sh", root.script, root.unit]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim();
                root.present = s !== "missing";
                root.on = root.present && (s === "active" || s === "activating");
            }
        }
    }
    Timer {
        id: settle

        interval: root.settleMs
        onTriggered: root.refresh(true)
    }
    Process {
        id: watcher

        running: root.present
        command: ["dbus-monitor", "--session", `type='signal',sender='org.freedesktop.systemd1',path='${root.unitPath}'`]
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("PropertiesChanged") >= 0)
                    settle.restart();
            }
        }
    }
}
