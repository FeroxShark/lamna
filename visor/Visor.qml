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
    readonly property string start: Quickshell.env("VISOR_ARCHIVO") ?? ""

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

    Process {
        running: root.start !== ""
        command: ["python3", Quickshell.shellPath("visor-listar"), root.start]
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
    FileView {
        id: volFile

        path: root.home + "/.config/visor/volumen"
        printErrors: false
        onLoaded: {
            const parts = text().trim().split(/\s+/);
            const v = parseFloat(parts[0]);
            if (!isNaN(v))
                root.volume = Math.max(0, Math.min(1, v));
            root.muted = parts[1] === "mudo";
        }
    }
    Timer {
        id: _save

        interval: 400
        onTriggered: Quickshell.execDetached(["sh", "-c", "mkdir -p \"$HOME/.config/visor\" && printf '%s %s\\n' \"$1\" \"$2\" > \"$HOME/.config/visor/volumen\"", "sh", String(root.volume.toFixed(2)), root.muted ? "mudo" : "voz"])
    }
}
