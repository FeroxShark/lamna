pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services as Services

// El acento sacado del fondo (Ferox 2026-11-10): el color dominante de la
// imagen del monitor principal (de un video, su cuadro de miniaturas.sh),
// leído en otro proceso por fondo/acento.py y dejado en
// Services.Ajustes.wallAccent. Ajustes decide si se usa (modo "fondo") y lo
// cruza con un fundido. Mira el archivo, no las vistas previas del selector:
// recorrer fondos no cambia el color hasta aplicar. Recuerda lo ya leído.
//
//     Acento.source        la imagen de la que sale el acento ahora
//     Acento.describe()    estado para el IPC
Singleton {
    id: root

    readonly property string source: {
        const p = Fondo.fileOf(Services.Ajustes.mainScreenName);
        return p ? Fondo.imageOf(p) : "";
    }
    property var cache: ({})
    property string lastError: ""
    property int reads: 0
    // Un video recién puesto puede no tener su cuadro todavía: se reintenta.
    property int retries: 0

    onSourceChanged: _read()
    Component.onCompleted: _read()

    function _read() {
        if (source === "")
            return;
        if (source in cache) {
            Services.Ajustes.wallAccent = cache[source];
            return;
        }
        // Si hay una lectura en curso, al terminar ve que cambió y vuelve acá.
        if (reader.running)
            return;
        retries = 0;
        reader.exec(["python3", "-I", Quickshell.shellPath("fondo/acento.py"), source]);
    }
    function describe(): string {
        return `fondo=${source || "-"} acento=${Services.Ajustes.wallAccent || "-"} modo=${Services.Ajustes.accentMode} lecturas=${reads} error=${lastError || "-"}`;
    }

    Process {
        id: reader

        property string target: ""

        onStarted: target = root.source
        stdout: StdioCollector {
            onStreamFinished: {
                const hex = text.trim();
                root.reads++;
                if (Services.Ajustes.validAccent(hex)) {
                    const c = Object.assign({}, root.cache);
                    c[reader.target] = hex;
                    root.cache = c;
                    root.lastError = "";
                    if (reader.target === root.source)
                        Services.Ajustes.wallAccent = hex;
                    else
                        root._read();
                } else {
                    root.lastError = `no se pudo leer ${reader.target}`; // i18n: no
                    if (root.retries++ < 3)
                        retry.restart();
                }
            }
        }
    }
    Timer {
        id: retry

        interval: 3000
        onTriggered: if (!reader.running) reader.exec(["python3", "-I", Quickshell.shellPath("fondo/acento.py"), root.source])
    }
}
