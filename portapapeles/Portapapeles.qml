pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.debug

// Historial del portapapeles (estilo Super+V), sobre cliphist. La vista es
// PortapapelesWindow (una capa por monitor, mapeada desde el arranque); el
// IPC, PortapapelesIpc.
//
//     Portapapeles.toggle("")      abre en el monitor enfocado o cierra
//     Portapapeles.choose(-1)      la elegida al portapapeles (wl-copy) y cierra
//     Portapapeles.remove(-1)      borra la elegida del historial
//     Portapapeles.askWipe()       pide confirmación para vaciar todo
//     Portapapeles.wipe()          vacía (solo con la confirmación pedida)
//
// Abrir corre `cliphist list` y el panel recién se abre con la lista leída
// (unos ms): la entrada nunca muestra una lista vieja que cambia a mitad del
// fade. Las imágenes se decodifican con `cliphist decode` a un temporal en
// un proceso aparte y entran con un fade al cargar. Elegir NO pega: deja la
// entrada en el portapapeles.
//
// La base de cliphist es la de siempre; una instancia de prueba la apunta a
// otro lado con CLIPHIST_DB_PATH (run.sh), que heredan los procesos.
Singleton {
    id: root

    property bool open: false
    // Pidió abrir y está esperando la lista.
    property bool loading: false
    // Monitor donde está (o estuvo) abierto; se conserva al cerrar para que
    // la salida se vea ahí.
    property string screenName: ""
    property string query: ""
    property int selected: 0
    // Primera fila visible, en filas (la vista la lleva a píxeles con un resorte).
    property real offset: 0
    // El "¿Vaciar todo?" del panel está a la vista.
    property bool confirmingWipe: false

    // Las entradas que se leen de cliphist, de la más nueva a la más vieja.
    readonly property int limit: 50
    readonly property int visibleRows: 7
    readonly property int wheelRows: 3
    // Ancho de la vista previa que se le pide a cliphist (caracteres): da
    // para las dos líneas de una fila.
    readonly property int previewWidth: 200
    // Un texto sin espacios de al menos esto, con letras y números, se toma
    // por un secreto (token, clave) y no se muestra completo.
    readonly property int secretMinLength: 24
    readonly property int secretShown: 4

    // { id, preview, kind: "text" | "image" | "secret", ext, size, w, h, masked, haystack }
    property var entries: []
    property var results: []
    readonly property var current: results[selected] ?? null
    readonly property real maxOffset: Math.max(0, results.length - visibleRows)
    // id → ruta de la miniatura ya decodificada.
    property var thumbs: ({})

    readonly property string tmpDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-portapapeles"

    // Una entrada salió de la lista (borrada): la vista la desvanece en su
    // lugar y sube las de abajo.
    signal removed(int index, var entry)

    // Para `status` y el checklist (Debug.spamTargets).
    readonly property string spamName: "portapapeles"
    property int opens: 0
    property int outsideClicks: 0
    property int copies: 0
    property int deletes: 0
    property string lastCopied: ""
    property string lastError: ""
    property int spamLeft: 0
    property real maxStep: 0
    property bool animating: false
    readonly property bool spamQuiet: !open && !loading && !animating
    property bool shown: false
    onShownChanged: {
        if (shown !== (open || loading)) {
            if (shown)
                show("");
            else
                hide();
        }
    }
    onOpenChanged: shown = open

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || "HDMI-A-1");
    }

    // --- Ciclo ----------------------------------------------------------------

    function show(screen: string) {
        if (open || loading)
            return;
        screenName = screen || focusedOutput();
        query = "";
        selected = 0;
        offset = 0;
        confirmingWipe = false;
        lastError = "";
        loading = true;
        lister.running = true;
    }
    function hide() {
        loading = false;
        confirmingWipe = false;
        open = false;
    }
    function toggle(screen: string) {
        if (open || loading)
            hide();
        else
            show(screen);
    }

    function _listed(text: string) {
        entries = Debug.mide("portapapeles.leer", () => _parse(text));
        _search();
        _decodeThumbs();
        if (!loading)
            return;
        loading = false;
        opens += 1;
        open = true;
    }

    // --- Selección y scroll ---------------------------------------------------

    function up() {
        if (results.length > 0)
            selected = (selected - 1 + results.length) % results.length;
        _follow();
    }
    function down() {
        if (results.length > 0)
            selected = (selected + 1) % results.length;
        _follow();
    }
    function select(i: int) {
        if (results.length === 0)
            return;
        selected = Math.max(0, Math.min(results.length - 1, i));
        _follow();
    }
    function scrollBy(rows: real) {
        scrollTo(offset + rows);
    }
    function wheel(notches: real) {
        scrollBy(-notches * wheelRows);
    }
    function scrollTo(rows: real) {
        offset = Math.max(0, Math.min(maxOffset, rows));
    }
    function _follow() {
        if (selected < Math.ceil(offset))
            scrollTo(selected);
        else if (selected + 1 > offset + visibleRows)
            scrollTo(selected + 1 - visibleRows);
    }

    // --- Acciones -------------------------------------------------------------

    // La elegida (o la de `index`) al portapapeles, y cierra.
    function choose(index: int) {
        const e = results[index >= 0 ? index : selected] ?? null;
        if (!e)
            return;
        copier.command = ["bash", "-c", `cliphist decode "$1" | wl-copy`, "portapapeles", e.id];
        copier.running = true;
        lastCopied = e.id;
        copies += 1;
        hide();
    }

    // Borra la elegida (o la de `index`). La lista cambia al instante; si
    // cliphist falla, se relee.
    function remove(index: int) {
        const i = index >= 0 ? index : selected;
        const e = results[i] ?? null;
        if (!e)
            return;
        confirmingWipe = false;
        entries = entries.filter(x => x.id !== e.id);
        _search();
        deletes += 1;
        removed(i, e);
        _deleteQueue.push(e.id);
        _runDeletes();
    }
    property var _deleteQueue: []
    function _runDeletes() {
        if (deleter.running || _deleteQueue.length === 0)
            return;
        const ids = _deleteQueue;
        _deleteQueue = [];
        deleter.command = ["bash", "-c", `dir=$1; shift; printf '%s\\t\\n' "$@" | cliphist delete || exit 1; for id; do rm -f "$dir/$id"-*; done`, "portapapeles", tmpDir].concat(ids);
        deleter.running = true;
    }

    function askWipe() {
        if (entries.length > 0)
            confirmingWipe = true;
    }
    function cancelWipe() {
        confirmingWipe = false;
    }
    function wipe() {
        if (!confirmingWipe)
            return;
        confirmingWipe = false;
        entries = [];
        thumbs = {};
        _search();
        wiper.running = true;
    }

    // Esc: primero suelta la confirmación, después cierra.
    function escape() {
        if (confirmingWipe)
            cancelWipe();
        else
            hide();
    }
    // Enter: confirma el vaciado si está preguntando, si no copia la elegida.
    function enter() {
        if (confirmingWipe)
            wipe();
        else
            choose(-1);
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    // --- Datos ------------------------------------------------------------------

    // Una línea de `cliphist list` es "<id>\t<vista previa>"; las imágenes
    // traen "[[ binary data 52 KiB png 1920x1080 ]]".
    function _parse(text: string): var {
        const out = [];
        const lines = text.split("\n");
        for (let i = 0; i < lines.length && out.length < limit; i++) {
            const line = lines[i];
            const tab = line.indexOf("\t");
            if (tab <= 0)
                continue;
            const id = line.slice(0, tab);
            const preview = line.slice(tab + 1);
            const img = /^\[\[ binary data (.+) (\w+) (\d+)x(\d+) \]\]$/.exec(preview);
            if (img) {
                out.push({ id: id, preview: preview, kind: "image", size: img[1], ext: img[2], w: Number(img[3]), h: Number(img[4]), masked: "", haystack: `imagen ${img[2]} ${img[3]}x${img[4]}` });
                continue;
            }
            const secret = _looksSecret(preview);
            out.push({ id: id, preview: preview, kind: secret ? "secret" : "text", size: "", ext: "", w: 0, h: 0, masked: secret ? preview.slice(0, secretShown) + "•".repeat(12) : "", haystack: preview.toLowerCase() });
        }
        return out;
    }
    function _looksSecret(p: string): bool {
        return p.length >= secretMinLength && !/\s/.test(p) && /[A-Za-z]/.test(p) && /\d/.test(p) && !/^[a-z]+:\/\//i.test(p) && !p.startsWith("/") && !p.startsWith("~");
    }

    function _search() {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        results = words.length === 0 ? entries : Debug.mide("portapapeles.buscar", () => entries.filter(e => words.every(w => e.haystack.indexOf(w) >= 0)));
        if (selected >= results.length)
            selected = Math.max(0, results.length - 1);
        scrollTo(offset);
        _follow();
    }
    onQueryChanged: {
        selected = 0;
        offset = 0;
        _search();
    }

    function thumbFile(e: var): string {
        return `${tmpDir}/${e.id}-${e.w}x${e.h}.${e.ext}`;
    }
    // Las imágenes que todavía no tienen miniatura, en un solo proceso.
    property bool _decodeAgain: false
    function _decodeThumbs() {
        if (decoder.running) {
            _decodeAgain = true;
            return;
        }
        const args = [];
        for (const e of entries)
            if (e.kind === "image" && !thumbs[e.id])
                args.push(e.id, thumbFile(e));
        if (args.length === 0)
            return;
        decoder.command = ["bash", "-c", `mkdir -p "$1"; shift; while [ $# -gt 1 ]; do id=$1 f=$2; shift 2; { [ -s "$f" ] || { cliphist decode "$id" > "$f.tmp" && mv "$f.tmp" "$f"; }; } && printf '%s\\t%s\\n' "$id" "$f"; done`, "portapapeles", tmpDir].concat(args);
        decoder.running = true;
    }

    function describe(): string {
        const c = current;
        return `portapapeles=${open ? "on" : (loading ? "cargando" : "off")} monitor=${screenName || "-"} enfocado=${focusedOutput()} entradas=${entries.length} consulta="${query}" resultados=${results.length} seleccion=${selected} primera=${offset.toFixed(2)} actual=${c ? c.id + ":" + c.kind : "-"} miniaturas=${Object.keys(thumbs).length} confirmando=${confirmingWipe} animando=${animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} clicksAfuera=${outsideClicks} copiadas=${copies} borradas=${deletes} ultima=${lastCopied || "-"} error=${lastError || "-"}`;
    }
    // Lo que se ve de cada resultado (los secretos, tapados).
    function list(): string {
        return results.map((e, i) => `${i === selected ? ">" : " "} ${e.id} ${e.kind} ${e.kind === "secret" ? e.masked : e.preview}`).join("\n") || "vacío";
    }

    // --- Procesos ---------------------------------------------------------------

    Process {
        id: lister
        command: ["cliphist", "-preview-width", String(root.previewWidth), "list"]
        stdout: StdioCollector {
            onStreamFinished: root._listed(text)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                // Sin base todavía cliphist dice esto: es la lista vacía.
                const t = text.trim();
                if (t !== "" && t.indexOf("please store something first") < 0) {
                    root.lastError = t;
                    console.warn("portapapeles: list:", t);
                }
            }
        }
    }
    Process {
        id: copier
        onExited: code => {
            if (code !== 0) {
                root.lastError = `copiar terminó con código ${code}`;
                console.warn("portapapeles:", root.lastError);
            }
        }
    }
    Process {
        id: deleter
        onExited: code => {
            if (code !== 0) {
                root.lastError = `borrar terminó con código ${code}`;
                console.warn("portapapeles:", root.lastError);
                lister.running = true;
            }
            root._runDeletes();
        }
    }
    Process {
        id: wiper
        command: ["bash", "-c", `cliphist wipe && rm -rf "$1"`, "portapapeles", root.tmpDir]
        onExited: code => {
            if (code !== 0) {
                root.lastError = `vaciar terminó con código ${code}`;
                console.warn("portapapeles:", root.lastError);
                lister.running = true;
            }
        }
    }
    Process {
        id: decoder
        stdout: SplitParser {
            onRead: line => {
                const tab = line.indexOf("\t");
                if (tab <= 0)
                    return;
                const next = Object.assign({}, root.thumbs);
                next[line.slice(0, tab)] = line.slice(tab + 1);
                root.thumbs = next;
            }
        }
        onExited: {
            if (root._decodeAgain) {
                root._decodeAgain = false;
                root._decodeThumbs();
            }
        }
    }

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            root.toggle(root.screenName);
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }

    Component.onCompleted: Debug.registrar(root)
}
