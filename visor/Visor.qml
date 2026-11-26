pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Estado del visor: la carpeta del archivo abierto, cuál se ve y el volumen.
// La lista la arma `visor-listar` (un Process async, nunca el hilo de UI) en
// el orden de Dolphin: último modificado primero.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    // El archivo (o la carpeta) con que se lanzó: lo pasa el script `visor`.
    // Cambia con `abrir()`: un `visor` nuevo reusa esta ventana (como VLC).
    property string start: Quickshell.env("VIEWER_FILE") || Quickshell.env("VISOR_ARCHIVO") || "" // lang-check: no

    readonly property list<string> videoExt: ["mp4", "mkv", "webm", "mov", "m4v", "avi"]
    // Lo que Qt no sabe leer y se convierte a PNG antes (`visor-convertir`).
    readonly property list<string> convertExt: ["avif"]
    // Lo que puede traer cuadros (se muestra con AnimatedImage).
    readonly property list<string> animatedExt: ["gif", "webp"]

    property var files: start === "" ? [] : [start]
    property int index: 0
    readonly property int total: files.length
    // El archivo que se ve. No es un binding de `files` e `index`: al llegar
    // la lista, los dos cambian uno detrás del otro y el archivo de en medio
    // se vería un instante.
    property string path: start
    property bool _batch: false
    readonly property string name: baseName(path)
    onIndexChanged: _sync()
    onFilesChanged: _sync()
    function _sync() {
        if (_batch)
            return;
        path = index >= 0 && index < files.length ? files[index] : "";
    }
    readonly property bool isVideo: kindOf(path) === "video"

    // Volumen (0 a 1) y silencio, guardados en ~/.config/visor/volumen.
    property real volume: 1
    property bool muted: false

    function baseName(p: string): string {
        return p.substring(p.lastIndexOf("/") + 1);
    }
    function extOf(p: string): string {
        const n = baseName(p);
        const i = n.lastIndexOf(".");
        return i < 0 ? "" : n.substring(i + 1).toLowerCase();
    }
    function kindOf(p: string): string {
        const e = extOf(p);
        if (videoExt.indexOf(e) >= 0)
            return "video";
        if (convertExt.indexOf(e) >= 0)
            return "convert";
        if (animatedExt.indexOf(e) >= 0)
            return "animated";
        return p === "" ? "" : "photo";
    }

    // La URL de un archivo local (con los caracteres raros escapados).
    function fileUrl(p: string): url {
        return "file://" + p.split("/").map(encodeURIComponent).join("/");
    }

    // Anterior/siguiente: circular, al pasar la última vuelve a la primera
    // (y al revés). Inicio/Fin usan goTo, que sí se queda en la punta.
    function go(delta: int) {
        if (total > 0)
            index = ((index + delta) % total + total) % total;
    }
    function goTo(i: int) {
        if (total > 0)
            index = Math.max(0, Math.min(total - 1, i));
    }

    function setVolume(v: real) {
        volume = Math.max(0, Math.min(1, v));
        if (volume > 0)
            muted = false;
        _save.restart();
    }
    function toggleMuted() {
        muted = !muted;
        _save.restart();
    }

    // --- Acciones del menú de click derecho (visor-acciones, async) -------

    // Las apps que abren el archivo del menú: [{ id, name, icon }].
    property var apps: []
    property string appsFor: ""
    readonly property bool appsLoading: _apps.running
    // Lo último que pasó (para el aviso y el IPC): `ok` y el texto.
    signal acted(string accion, bool ok, string detalle)

    function accion(nombre: string, p: string, extra: string) {
        if (p === "")
            return;
        const cmd = [Quickshell.shellPath("visor-acciones"), nombre];
        if (extra !== "")
            cmd.push(extra);
        cmd.push(p);
        _accionC.createObject(root, { nombre: nombre, archivo: p, command: cmd, running: true });
    }
    function cargarApps(p: string) {
        if (p === appsFor)
            return;
        appsFor = p;
        apps = [];
        _apps.running = false;
        _apps.command = [Quickshell.shellPath("visor-acciones"), "apps", p];
        _apps.running = true;
    }
    // Otro archivo en esta misma ventana (lo pide el script `visor` por IPC
    // cuando ya hay uno abierto): se ve enseguida y su carpeta llega después.
    function abrir(p: string) {
        if (p === "")
            return;
        _batch = true;
        start = p;
        files = [p];
        index = 0;
        _batch = false;
        _sync();
        _listar.running = false;
        _listar.command = ["python3", Quickshell.shellPath("visor-listar"), p];
        _listar.running = true;
    }

    // Saca de la lista un archivo que ya no está (la papelera) y muestra el
    // que quedó en su lugar.
    function quitar(p: string) {
        const at = files.indexOf(p);
        if (at < 0)
            return;
        const next = files.slice();
        next.splice(at, 1);
        _batch = true;
        files = next;
        index = Math.min(index > at ? index - 1 : index, Math.max(0, next.length - 1));
        _batch = false;
        _sync();
    }

    Component {
        id: _accionC

        Process {
            property string nombre
            property string archivo

            stderr: StdioCollector {
                id: _err
            }
            onExited: code => {
                const ok = code === 0;
                if (ok && nombre === "papelera")
                    root.quitar(archivo);
                if (!ok)
                    console.warn("visor-acciones", nombre, "falló:", _err.text.trim());
                root.acted(nombre, ok, ok ? "" : _err.text.trim());
                destroy();
            }
        }
    }
    Process {
        id: _apps

        stdout: StdioCollector {
            onStreamFinished: {
                root.apps = text.split("\n").filter(l => l !== "").map(l => {
                    const c = l.split("\t");
                    return { id: c[0], name: c[1] ?? c[0], icon: c[2] ?? "" };
                });
            }
        }
    }

    Process {
        id: _listar

        Component.onCompleted: {
            if (root.start === "")
                return;
            command = ["python3", Quickshell.shellPath("visor-listar"), root.start];
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l !== "");
                if (lines.length === 0)
                    return;
                // El archivo con que se abrió: se busca por nombre (la ruta
                // que llega puede pasar por un enlace simbólico).
                const want = root.baseName(root.start);
                const at = lines.findIndex(l => root.baseName(l) === want);
                root._batch = true;
                root.files = lines;
                root.index = Math.max(0, at);
                root._batch = false;
                root._sync();
            }
        }
        onExited: code => {
            if (code !== 0)
                console.warn("visor-listar falló, código", code);
        }
    }

    // Volumen guardado.
    readonly property string _cfgBase: Quickshell.env("XDG_CONFIG_HOME") || (root.home + "/.config")
    readonly property string _volPath: _cfgBase + "/viewer/volume"
    readonly property string _legacyVolPath: _cfgBase + "/visor/volumen" // lang-check: no
    property bool _legacyVolTried: false
    function _parseVolume(text: string) {
        const parts = text.trim().split(/\s+/);
        const v = parseFloat(parts[0]);
        if (!isNaN(v))
            root.volume = Math.max(0, Math.min(1, v));
        // lang-check: legacy-start
        root.muted = parts[1] === "muted" || parts[1] === "mudo";
        // lang-check: legacy-end
    }
    FileView {
        id: volFile

        path: root._volPath
        printErrors: false
        onLoaded: root._parseVolume(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound && !root._legacyVolTried) {
                root._legacyVolTried = true;
                legacyVolFile.path = root._legacyVolPath;
            }
        }
    }
    FileView {
        id: legacyVolFile

        path: ""
        printErrors: false
        onLoaded: {
            if (path !== "")
                root._parseVolume(text());
        }
    }
    Timer {
        id: _save

        interval: 400
        onTriggered: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && printf "%s %s\\n" "$2" "$3" > "$4"', "sh", root._cfgBase + "/viewer", String(root.volume.toFixed(2)), root.muted ? "muted" : "unmuted", root._volPath]) // i18n: no
    }
}
