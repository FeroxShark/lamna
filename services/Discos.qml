pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Los discos conectados, para la ventana Discos (discos/; pedido de Ferox
// 2026-10-11: saber cuál es un pendrive y si está enchufado). Solo lectura:
// acá no se monta, desmonta ni expulsa nada.
//
//     Discos.local       los de esta PC, los extraíbles primero
//     Discos.remote      los del servidor (`host`), leídos por ssh
//     Discos.refresh()   relee los dos (lo que hace la ventana al abrirse)
//
// Cada disco es lo que arma services/discos.py (el formato está ahí):
// `{ id, nombre, conexion, extraible, tamano, estado, detalle, particiones }`.
//
// Los de esta PC los sigue un discos.py que queda corriendo: avisa solo
// cuando udev ve un enchufe o cambia la tabla de montajes (sin sondeo), y
// una línea por su stdin le pide releer (lo ocupado no avisa). Está siempre
// prendido para que la ventana abra con los datos puestos. Los del servidor
// son una corrida por pedido: `ssh -o BatchMode=yes -o ConnectTimeout=5`.
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("services/discos.py")
    // El equipo de la sección "Servidor": un Host de ~/.ssh/config al que se
    // entra sin contraseña (SHELL_DISCOS_SERVIDOR en run.sh).
    property string host: Quickshell.env("SHELL_DISCOS_SERVIDOR") || "servidor"

    property var local: []
    property string localError: ""
    property int localReads: 0
    // Ya llegó la primera lectura.
    property bool localLoaded: false

    property var remote: []
    // Por qué no contestó, en una frase ("" si contestó).
    property string remoteError: ""
    // Contestó alguna vez, bien o mal.
    property bool remoteLoaded: false
    readonly property bool remoteLoading: remoteReader.running
    property int remoteReads: 0
    // Cuándo contestó (ms), para decir la hora de la lectura.
    property real remoteAt: 0

    function refresh() {
        refreshLocal();
        refreshRemote();
    }
    function refreshLocal() {
        if (watcher.running)
            watcher.write("\n");
    }
    function refreshRemote() {
        // Un pedido en medio de una lectura no se pierde: se relee al terminar.
        if (remoteReader.running)
            remoteReader.again = true;
        else
            remoteReader.running = true;
    }

    function usb(list: var): int {
        return list.filter(d => d.extraible).length;
    }
    function brief(list: var): string {
        return "[" + list.map(d => `${d.id}:${d.nombre || "?"}:${d.extraible ? "ext" : "int"}:${d.estado}:${d.particiones.length}`).join(", ") + "]";
    }
    function describe(): string {
        return `locales=${local.length} extraibles=${usb(local)} lecturas=${localReads} errorLocal=${localError || "-"} vigia=${watcher.running}`
            + ` servidor=${host} discosServidor=${remote.length} leyendo=${remoteLoading} lecturasServidor=${remoteReads} errorServidor=${remoteError || "-"}`
            + ` local=${brief(local)} remoto=${brief(remote)}`;
    }

    Process {
        id: watcher

        property string last: ""

        command: ["python3", root.script]
        running: true
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                root.localReads += 1;
                // Lo que no cambió no rearma la vista.
                if (line === watcher.last)
                    return;
                watcher.last = line;
                try {
                    const data = JSON.parse(line);
                    root.localError = data.ok ? "" : data.error;
                    root.local = data.ok ? data.discos : [];
                } catch (e) {
                    root.localError = `discos.py: ${e}`;
                }
                root.localLoaded = true;
                if (root.localError !== "")
                    console.warn("Discos:", root.localError);
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("discos.py:", line)
        }
        onExited: {
            console.warn("Discos: discos.py terminó, se reintenta en 5 s");
            watcher.last = "";
            rewatch.restart();
        }
    }
    Timer {
        id: rewatch
        interval: 5000
        onTriggered: watcher.running = true
    }
    Component.onDestruction: watcher.running = false

    Process {
        id: remoteReader

        property bool again: false

        command: ["python3", root.script, "--servidor", root.host]
        stdout: StdioCollector {
            onStreamFinished: {
                let data = null;
                try {
                    data = JSON.parse(text);
                } catch (e) {
                    data = { ok: false, error: "no se entendió la respuesta" };
                }
                // Sin respuesta no se dejan los discos de antes: ya no se
                // sabe si siguen ahí.
                root.remoteError = data.ok ? "" : data.error;
                root.remote = data.ok ? data.discos : [];
                root.remoteAt = Date.now();
                root.remoteReads += 1;
                root.remoteLoaded = true;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("discos.py (servidor):", text.trim());
            }
        }
        onExited: {
            if (!again)
                return;
            again = false;
            running = true;
        }
    }
}
