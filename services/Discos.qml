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
//     Discos.watching    la ventana está a la vista: el servidor se relee solo
//
// Cada disco es lo que arma services/discos.py (el formato está ahí):
// `{ id, nombre, conexion, extraible, tamano, estado, detalle, particiones }`.
//
// Los de esta PC los sigue un discos.py que queda corriendo: avisa solo
// cuando udev ve un enchufe o cambia la tabla de montajes (sin sondeo), y
// una línea por su stdin le pide releer (lo ocupado no avisa). Está siempre
// prendido para que la ventana abra con los datos puestos. Los del servidor
// son una corrida por lectura (`ssh -o BatchMode=yes -o ConnectTimeout=5`),
// nunca dos a la vez: por pedido (`refreshRemote`) y, mientras la ventana
// está a la vista (`watching`), una cada `remoteEvery` y otra cuando vuelve a
// tomar el foco (`pollRemote`). Esas van calladas: no dicen "Consultando…" y,
// si el servidor contestó lo mismo, no tocan la lista. Con la ventana cerrada
// u oculta no corre nada, y la lectura que estuviera en vuelo se corta.
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("services/discos.py")
    // El equipo de la sección "Servidor": un Host de ~/.ssh/config al que se
    // entra sin contraseña (SHELL_DISCOS_SERVIDOR, en ~/.config/shell/entorno).
    // Vacío = no hay servidor: no corre ssh y la ventana no muestra la columna.
    readonly property string _serverEnv: Quickshell.env("SHELL_DISKS_SERVER") || Quickshell.env("SHELL_DISCOS_SERVIDOR") || "" // lang-check: no
    property string host: _serverEnv
    readonly property bool hasRemote: host !== ""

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
    // Una lectura pedida está en curso (las automáticas no se anuncian).
    readonly property bool remoteLoading: remoteReader.running && !remoteReader.quiet
    property int remoteReads: 0
    // Cuándo contestó bien por última vez (ms), para decir la hora de la
    // lectura; una que falla no la mueve.
    property real remoteAt: 0
    // Cuándo terminó la última lectura (ms), buena o mala.
    property real remoteTried: 0

    // La pone la vista: la ventana Discos está abierta y a la vista.
    property bool watching: false
    // Cada cuánto se relee el servidor con la ventana a la vista (ms), y lo
    // mínimo entre una lectura y la automática siguiente (el foco que va y
    // viene no arma una ráfaga de ssh).
    readonly property int remoteEvery: 20000
    readonly property int remoteGap: 3000
    // Lo que se espera a una lectura en vuelo al irse la ventana, antes de
    // cortarla (abrir y cerrar seguido no lanza y mata un ssh cada vez).
    readonly property int remoteLinger: 1000

    onWatchingChanged: {
        if (watching) {
            linger.stop();
            pollRemote();
        } else if (remoteReader.running) {
            linger.restart();
        }
    }

    function refresh() {
        refreshLocal();
        refreshRemote();
    }
    function refreshLocal() {
        if (watcher.running)
            watcher.write("\n");
    }
    function refreshRemote() {
        if (!hasRemote)
            return;
        remoteReader.quiet = false;
        // Un pedido en medio de una lectura no se pierde: se relee al terminar.
        if (remoteReader.running)
            remoteReader.again = true;
        else
            remoteReader.running = true;
    }
    // La lectura automática: callada, y solo si no hay otra en curso ni una
    // recién terminada. El ciclo vuelve a contar desde acá.
    function pollRemote() {
        if (!hasRemote || !watching || remoteReader.running || Date.now() - remoteTried < remoteGap)
            return;
        cycle.restart();
        remoteReader.quiet = true;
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
            + ` servidor=${host || "-"} discosServidor=${remote.length} leyendo=${remoteReader.running} lecturasServidor=${remoteReads} errorServidor=${remoteError || "-"}`
            + ` mirando=${watching} ciclo=${cycle.running} leido=${remoteAt > 0 ? Qt.formatTime(new Date(remoteAt), "HH:mm:ss") : "-"}`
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
                    root.localError = `discos.py: ${e}`; // i18n: no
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
    Component.onDestruction: {
        watcher.running = false;
        remoteReader.running = false;
    }

    Timer {
        id: cycle
        interval: root.remoteEvery
        repeat: true
        running: root.watching && root.hasRemote
        onTriggered: root.pollRemote()
    }
    // La ventana se fue con una lectura en vuelo: se corta (discos.py se
    // lleva a su ssh).
    Timer {
        id: linger
        interval: root.remoteLinger
        onTriggered: {
            remoteReader.again = false;
            remoteReader.running = false;
        }
    }

    Process {
        id: remoteReader

        property bool again: false
        // Lectura automática: no se anuncia.
        property bool quiet: false
        // La última respuesta, tal cual: la que no cambió no rearma la vista.
        property string last: ""

        command: ["python3", root.script, "--servidor", root.host]
        stdout: StdioCollector {
            onStreamFinished: {
                // discos.py siempre contesta una línea: sin ninguna, es una
                // lectura cortada (la ventana se fue), no una respuesta.
                if (text.trim() === "")
                    return;
                root.remoteTried = Date.now();
                root.remoteReads += 1;
                if (text !== remoteReader.last) {
                    remoteReader.last = text;
                    let data = null;
                    try {
                        data = JSON.parse(text);
                    } catch (e) {
                        data = { ok: false, error: "no se entendió la respuesta" }; // i18n: no
                    }
                    // Sin respuesta no se dejan los discos de antes: ya no
                    // se sabe si siguen ahí.
                    root.remoteError = data.ok ? "" : data.error;
                    root.remote = data.ok ? data.discos : [];
                }
                if (root.remoteError === "")
                    root.remoteAt = root.remoteTried;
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
            linger.stop();
            if (!again)
                return;
            again = false;
            running = true;
        }
    }
}
