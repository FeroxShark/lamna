pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.ui
import qs.glass

// El fondo de pantalla: qué imagen va en cada monitor, de dónde sale y cómo
// se cambia. La vista es FondoWindow (una capa background por monitor,
// solo con SHELL_FONDO=1); el selector es Fondos / FondosWindow; el IPC,
// FondoIpc.
//
// Formato compartido con ~/.local/bin/fondo-poner y el fondo provisorio
// (fondo.service, ~/.config/quickshell/fondo): la ruta absoluta de la
// imagen, una línea, en ~/.config/fondo/<salida>, y ~/.config/fondo/todos
// para los monitores que no tienen la suya. Un archivo por salida le gana a
// `todos`. Acá se leen con FileView (watchChanges: cambiar por fuera, con
// fondo-poner o la acción de Thunar, se ve igual) y se escriben con un
// proceso aparte, sin bloquear.
//
//     Fondo.pathOf("DP-1")               la imagen que ese monitor tiene que mostrar
//     Fondo.poner(ruta, "todos")         la aplica a todos (y borra las propias)
//     Fondo.poner(ruta, "DP-1")          solo a ese monitor
//     Fondo.preview("DP-1", ruta)        la muestra ahí sin escribir nada
//     Fondo.previewAll(ruta)             la muestra en todos (lo que haría «todos»)
//     Fondo.clearPreviews()              vuelve a lo que dicen los archivos
Singleton {
    id: root

    // El vidrio líquido (qs.vidrio) refracta la imagen de cada monitor: con
    // esto sigue también los previews del selector.
    Component.onCompleted: Glass.wallpaper = root

    // SHELL_WALLPAPER=1: el shell dibuja el fondo (FondoWindow). Mientras corra
    // fondo.service, apagado: las dos capas se taparían.
    readonly property string _wallpaperEnv: Quickshell.env("SHELL_WALLPAPER") || Quickshell.env("SHELL_FONDO") || "" // lang-check: no
    readonly property bool enabled: _wallpaperEnv === "1"
    readonly property string home: Quickshell.env("HOME")
    // SHELL_WALLPAPER_CONFIG: otro directorio de config (una instancia de prueba
    // que no pise el fondo de Ferox).
    readonly property string _configEnv: Quickshell.env("SHELL_WALLPAPER_CONFIG") || Quickshell.env("SHELL_FONDO_CONFIG") || "" // lang-check: no
    readonly property string dir: _configEnv || (home + "/.config/fondo/")
    // De dónde saca el selector las imágenes (jpg, jpeg, png; sin recursión).
    readonly property string _wallpapersDirEnv: Quickshell.env("SHELL_WALLPAPERS_DIR") || Quickshell.env("SHELL_FONDOS_DIR") || "" // lang-check: no
    readonly property string wallpapersDir: _wallpapersDirEnv || (home + "/Pictures/Wallpapers")
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (home + "/.cache")) + "/shell/fondos"

    // Lo que dice ~/.config/fondo/todos.
    property string all: ""
    // Lo que dice ~/.config/fondo/<salida>, por salida (lo escriben los
    // lectores de abajo).
    property var own: ({})
    // Previews en curso, por salida: le ganan a los archivos.
    property var previews: ({})
    readonly property bool previewing: Object.keys(previews).length > 0

    // Lo que cada FondoWindow dibuja de verdad (lo escribe ella): por
    // salida, { showing, slots, pending, animating }. Para `status`: si
    // `showing` no coincide con pathOf(salida), la vista quedó trabada.
    property var drawn: ({})
    function _setDrawn(output: string, info: var) {
        const d = Object.assign({}, drawn);
        d[output] = info;
        drawn = d;
    }

    // Para `status`.
    property int puts: 0
    property string lastPut: ""
    property string lastError: ""

    // Si lo que dicen los archivos no llega a coincidir con el preview (el
    // proceso falló, el archivo no se pudo leer), el preview se suelta igual
    // pasado esto.
    readonly property int commitTtlMs: 1000

    // Extensiones de video (las mismas que fondo/miniaturas.sh).
    readonly property list<string> videoExts: ["mp4", "webm", "mkv", "mov", "m4v"]
    function isVideo(path: string): bool {
        const dot = path.lastIndexOf(".");
        return dot > 0 && videoExts.indexOf(path.substring(dot + 1).toLowerCase()) >= 0;
    }
    // Lo que se dibuja en una ranura para esa ruta: la imagen misma, o el
    // frame del video (el que saca miniaturas.sh, con el md5 de la ruta del
    // video) que se ve mientras mpvpaper arranca y como respaldo.
    function imageOf(path: string): string {
        return isVideo(path) ? cacheDir + "/videos/" + Qt.md5(path) + ".jpg" : path;
    }

    // La imagen según los archivos (sin preview).
    function fileOf(output: string): string {
        return own[output] || all;
    }
    // La imagen que ese monitor tiene que mostrar ahora.
    function pathOf(output: string): string {
        return previews[output] ?? fileOf(output);
    }

    function preview(output: string, path: string) {
        if (previews[output] === path)
            return;
        const p = Object.assign({}, previews);
        p[output] = path;
        previews = p;
    }
    // Un preview en cada monitor, en una sola asignación (un cambio de
    // `previews`, no uno por salida). Si ya mostraban esa, no hace nada.
    function previewAll(path: string) {
        const outs = Quickshell.screens.map(s => s.name);
        if (outs.every(o => previews[o] === path))
            return;
        const p = {};
        for (const o of outs)
            p[o] = path;
        previews = p;
    }
    // Suelta los previews de todos los monitores salvo ese.
    function clearPreviewsExcept(output: string) {
        if (Object.keys(previews).every(o => o === output))
            return;
        const p = {};
        if (output in previews)
            p[output] = previews[output];
        previews = p;
    }
    function clearPreview(output: string) {
        if (!(output in previews))
            return;
        const p = Object.assign({}, previews);
        delete p[output];
        previews = p;
    }
    function clearPreviews() {
        if (previewing)
            previews = ({});
    }

    // Escribe la ruta en ~/.config/fondo/<salida> ("todos" borra además las
    // de cada monitor, así de verdad aplica a todos). El preview de esa
    // salida se suelta solo cuando el archivo ya dice lo mismo (ver
    // FondoWindow), o pasado commitTtlMs.
    // Se emite en cada poner, aunque la ruta sea la misma que ya estaba:
    // elegir de nuevo un video que falló es pedir que se reintente
    // (FondoVideo, Ferox 2026-11-15: instaló mpvpaper y el video no arrancaba).
    signal applied(string path, string output)

    function set(path: string, output: string) {
        const salida = output || "todos";
        applied(path, salida);
        queue.push({ path: path, output: salida });
        _next();
    }

    function describe(): string {
        const outs = Quickshell.screens.map(s => {
            const want = pathOf(s.name);
            let t = `${s.name}=${want}${previews[s.name] !== undefined ? "(preview)" : ""}`;
            const d = drawn[s.name];
            if (d) {
                t += ` dibuja=${d.showing || "-"}${d.showing !== want ? "(DESFASE)" : ""} ranuras=[${d.slots}]`;
                if (d.pending)
                    t += ` pendiente=${d.pending}`;
                if (d.animating)
                    t += " animando";
            }
            return t;
        });
        return `fondo=${enabled ? "shell" : "externo"} todos=${all} ${outs.join(" ")} escrituras=${puts} ultima=${lastPut}${lastError ? " error=" + lastError : ""} video=${WallpaperVideo.describe()}`;
    }

    property var queue: []
    function _next() {
        if (writer.running || queue.length === 0)
            return;
        const job = queue.shift();
        const others = job.output === "todos" ? Quickshell.screens.map(s => s.name) : [];
        // El selector pasa el frame fijo de un video (<caché>/videos/<md5>.jpg):
        // se escribe el video, para que se mueva. Y a todo video se le asegura
        // su frame, que es lo que se ve mientras mpvpaper arranca.
        writer.command = ["bash", "-c",
            'set -e; d=$1; p=$(realpath "$2"); s=$3; c=$4; w=$5; shift 5; [ -f "$p" ] || { echo "no existe: $p" >&2; exit 2; }; ' +
            'case "$p" in "$c"/videos/*.jpg) k=$(basename "$p" .jpg); for v in "$w"/videos/*; do [ -f "$v" ] && [ "$(printf %s "$v" | md5sum | cut -c1-32)" = "$k" ] && p=$v && break; done;; esac; ' +
            'case "${p,,}" in *.mp4|*.webm|*.mkv|*.mov|*.m4v) f=$c/videos/$(printf %s "$p" | md5sum | cut -c1-32).jpg; mkdir -p "$c/videos"; ' +
            '[ -s "$f" ] || { ffmpeg -loglevel error -y -ss 1 -i "$p" -frames:v 1 -q:v 3 "$f.tmp.jpg" </dev/null || true; [ -s "$f.tmp.jpg" ] || ffmpeg -loglevel error -y -i "$p" -frames:v 1 -q:v 3 "$f.tmp.jpg" </dev/null || true; [ ! -s "$f.tmp.jpg" ] || mv -f "$f.tmp.jpg" "$f"; };; esac; ' + // i18n: no
            'mkdir -p "$d"; printf "%s\\n" "$p" > "$d/$s"; for o; do rm -f "$d/$o"; done', // i18n: no
            "wallpaper", dir, job.path, job.output, cacheDir, wallpapersDir].concat(others);
        lastPut = `${job.output}: ${job.path}`;
        writer.running = true;
    }

    property Process writer: Process {
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.lastError = text.trim();
            }
        }
        onExited: code => {
            if (code === 0) {
                root.puts += 1;
                root.lastError = "";
                root.commitTimer.restart();
            } else {
                console.warn(`Fondo: no se pudo escribir (${code}): ${root.lastError}`);
                root.clearPreviews();
            }
            root._next();
        }
    }
    property Timer commitTimer: Timer {
        interval: root.commitTtlMs
        onTriggered: root.clearPreviews()
    }

    property FileView todosFile: FileView {
        path: root.dir + "todos"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.all = text().trim()
        onLoadFailed: error => {
            root.all = "";
            if (error !== FileViewError.FileNotFound)
                console.warn("Fondo: no se pudo leer todos:", FileViewError.toString(error));
        }
    }

    // Un lector por salida.
    property Variants readers: Variants {
        model: Quickshell.screens

        FileView {
            required property ShellScreen modelData
            path: root.dir + modelData.name
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: root._setOwn(modelData.name, text().trim())
            onLoadFailed: error => {
                root._setOwn(modelData.name, "");
                if (error !== FileViewError.FileNotFound)
                    console.warn(`Fondo: no se pudo leer ${modelData.name}:`, FileViewError.toString(error));
            }
        }
    }
    function _setOwn(output: string, path: string) {
        if (own[output] === path)
            return;
        const o = Object.assign({}, own);
        o[output] = path;
        own = o;
    }
}
