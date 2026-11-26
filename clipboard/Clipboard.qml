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
//     Portapapeles.askWipe()       pide confirmación para vaciar todo
//     Portapapeles.wipe()          vacía (solo con la confirmación pedida)
//     Portapapeles.openMenu(i, x)  el menú de la fila (click derecho): Fijar
//     Portapapeles.pin(-1)         fija la elegida; unpin(-1) la desfija
//
// Abrir corre `cliphist list` y el panel recién se abre con la lista leída
// (unos ms): la entrada nunca muestra una lista vieja que cambia a mitad del
// fade. Las imágenes se decodifican con `cliphist decode` a un temporal en
// un proceso aparte y entran con un fade al cargar. Elegir NO pega: deja la
// entrada en el portapapeles.
//
// Las fijadas (pedido 2026-10-10) son del shell, no de cliphist: al fijar,
// el contenido se copia a `pinDir` (un archivo por fijada más el índice
// fijadas.json), así no se van cuando el historial rota, ni con "Vaciar
// todo", ni al reiniciar el shell. Van siempre arriba, en el orden en que se
// fijaron, y la del historial que es la misma no se repite debajo.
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
    // El historial sin las que ya están fijadas.
    property var entries: []
    // Lo que se ve: las fijadas que coinciden y debajo el historial.
    property var results: []
    // Lo que dio cliphist, sin sacarle las fijadas.
    property var _raw: []

    // Las fijadas: como una entrada, más `pinned`, `key` (= id, empieza con
    // "f": no choca con los ids de cliphist), `src` (el id de cliphist del que
    // salió, para no repetirla en el historial) y `file` (su contenido).
    property var pins: []
    readonly property int total: pins.length + entries.length
    // Carpeta de las fijadas. Una instancia de prueba la apunta a /tmp con
    // SHELL_CLIPBOARD_PINS (run.sh).
    readonly property string _pinEnv: Quickshell.env("SHELL_CLIPBOARD_PINS") || Quickshell.env("SHELL_PORTAPAPELES_FIJADAS") // lang-check: no
    readonly property string _dataDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/shell"
    readonly property string pinDir: _pinEnv || (_dataDir + "/clipboard")
    readonly property string _legacyPinDir: _dataDir + "/portapapeles" // lang-check: no
    property bool _pinDirReady: _pinEnv !== ""
    property bool _legacyPinTried: false
    // El menú de una fila (click derecho, o la tecla Menú sobre la elegida):
    // su índice en `results` (-1 = cerrado), dónde fue el click (x en el
    // panel; negativo = contra el borde derecho) y qué ofrece.
    property int menuIndex: -1
    property real menuX: -1
    property bool menuPinned: false
    property int pinCount: 0
    property int unpinCount: 0
    readonly property var current: results[selected] ?? null
    readonly property real maxOffset: Math.max(0, results.length - visibleRows)
    // id → ruta de la miniatura ya decodificada.
    property var thumbs: ({})

    readonly property string tmpDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-portapapeles"

    // Para `status` y el checklist (Debug.spamTargets).
    readonly property string spamName: "portapapeles"
    property int opens: 0
    property int outsideClicks: 0
    property int copies: 0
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
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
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
        closeMenu();
        open = false;
    }
    function toggle(screen: string) {
        if (open || loading)
            hide();
        else
            show(screen);
    }

    function _listed(text: string) {
        _raw = Debug.measure("portapapeles.leer", () => _parse(text));
        _adopt();
        if (_dropping !== "") {
            _dropPin(_dropping);
            _dropping = "";
        }
        _rebuild();
        _decodeThumbs();
        if (!loading)
            return;
        loading = false;
        opens += 1;
        open = true;
    }

    // --- Selección y scroll ---------------------------------------------------

    function up() {
        closeMenu();
        if (results.length > 0)
            selected = (selected - 1 + results.length) % results.length;
        _follow();
    }
    function down() {
        closeMenu();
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
    // El menú cuelga de su fila: si la lista se mueve, se cierra.
    onOffsetChanged: closeMenu()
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
        if (e.pinned) {
            // Una imagen va con su tipo; el texto, como lo detecte wl-copy
            // (igual que el que sale de cliphist).
            copier.command = ["bash", "-c", `if [ -n "$2" ]; then wl-copy -t "$2" < "$1"; else wl-copy < "$1"; fi`, "portapapeles", e.file, e.kind === "image" ? `image/${e.ext}` : ""]; // i18n: no
            // cliphist la va a guardar de nuevo con otro id: la próxima
            // lista se lo queda como `src` (_adopt).
            e.adopt = true;
        } else {
            copier.command = ["bash", "-c", `cliphist decode "$1" | wl-copy`, "portapapeles", e.id]; // i18n: no
        }
        copier.running = true;
        lastCopied = e.id;
        copies += 1;
        hide();
    }

    function askWipe() {
        closeMenu();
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
        // Las fijadas quedan: son del shell, no de cliphist.
        _raw = [];
        thumbs = {};
        _rebuild();
        wiper.running = true;
    }

    // Esc: primero suelta el menú o la confirmación, después cierra.
    function back() {
        if (menuIndex >= 0)
            closeMenu();
        else if (confirmingWipe)
            cancelWipe();
        else
            hide();
    }
    // Enter: la opción del menú si está abierto, confirma el vaciado si está
    // preguntando, si no copia la elegida.
    function enter() {
        if (menuIndex >= 0)
            menuAct();
        else if (confirmingWipe)
            wipe();
        else
            choose(-1);
    }

    // --- Fijadas ----------------------------------------------------------------

    // Abre el menú de una fila (la elegida con -1) y la deja elegida.
    function openMenu(index: int, x: real) {
        const i = index >= 0 ? index : selected;
        const e = results[i] ?? null;
        if (!open || !e)
            return;
        confirmingWipe = false;
        select(i);
        menuPinned = e.pinned === true;
        menuX = x;
        menuIndex = i;
    }
    function closeMenu() {
        menuIndex = -1;
    }
    function menuAct() {
        const i = menuIndex;
        if (i < 0)
            return;
        if (menuPinned)
            unpin(i);
        else
            pin(i);
    }

    // Fija una entrada del historial: copia su contenido a `pinDir` y recién
    // con el archivo escrito (unos ms) la sube; la selección viaja con ella.
    property var _pinning: null
    function pin(index: int) {
        const e = results[index >= 0 ? index : selected] ?? null;
        closeMenu();
        if (!e || e.pinned || pinner.running)
            return;
        _pinSeq += 1;
        const key = `f${Date.now().toString(36)}${_pinSeq}`;
        _pinning = { key: key, src: e.id, kind: e.kind, preview: e.preview, ext: e.ext, size: e.size, w: e.w, h: e.h };
        pinner.command = ["bash", "-c", `umask 077; mkdir -p "$1" && cliphist decode "$2" > "$3.tmp" && [ -s "$3.tmp" ] && mv "$3.tmp" "$3"`, "portapapeles", pinDir, e.id, _pinFile(_pinning)]; // i18n: no
        pinner.running = true;
    }
    property int _pinSeq: 0

    // Desfija: si el historial todavía la tiene, vuelve a su lugar; si ya
    // rotó, vuelve a cliphist como la más nueva (desfijar no borra nada).
    property string _dropping: ""
    function unpin(index: int) {
        const e = results[index >= 0 ? index : selected] ?? null;
        closeMenu();
        if (!e || !e.pinned || unpinner.running)
            return;
        const kept = _raw.some(r => _covers(e, r));
        unpinner.command = ["bash", "-c", `if [ "$1" = 1 ]; then cliphist store < "$2" || exit 1; fi; rm -f "$2"`, "portapapeles", kept ? "0" : "1", e.file]; // i18n: no
        if (kept) {
            _dropPin(e.key);
            _rebuild();
        } else {
            // Sigue a la vista hasta que cliphist la tenga (unos ms): no
            // desaparece para volver a aparecer.
            _dropping = e.key;
        }
        unpinCount += 1;
        unpinner.running = true;
    }

    function _pinFile(p: var): string {
        return `${pinDir}/${p.key}.${p.kind === "image" ? p.ext : "txt"}`;
    }
    // Una fijada guardada, como entrada de la lista.
    function _pinEntry(p: var): var {
        const secret = p.kind === "secret";
        return {
            id: p.key, key: p.key, pinned: true, src: p.src, kind: p.kind, preview: p.preview, ext: p.ext, size: p.size, w: p.w, h: p.h,
            masked: secret ? p.preview.slice(0, secretShown) + "•".repeat(12) : "",
            haystack: p.kind === "image" ? `imagen ${p.ext} ${p.w}x${p.h}` : p.preview.toLowerCase(), // i18n: no
            file: _pinFile(p), adopt: false
        };
    }
    // ¿La entrada `e` del historial es la fijada `p`? Por el id del que
    // salió, o por el texto si la vista previa lo trae entero. Una imagen,
    // solo por el id: dos capturas distintas dan la misma vista previa.
    function _covers(p: var, e: var): bool {
        if (p.kind !== e.kind || p.preview !== e.preview)
            return false;
        return p.src === e.id || (e.kind !== "image" && e.preview.length < previewWidth);
    }
    // Una fijada que se volvió a copiar tiene id nuevo en cliphist: es la
    // más nueva con su misma vista previa.
    function _adopt() {
        let changed = false;
        for (const p of pins) {
            if (!p.adopt)
                continue;
            p.adopt = false;
            const e = _raw.find(r => r.kind === p.kind && r.preview === p.preview);
            if (e && e.id !== p.src) {
                p.src = e.id;
                changed = true;
            }
        }
        if (changed)
            _savePins();
    }
    function _dropPin(key: string) {
        pins = pins.filter(p => p.key !== key);
        _savePins();
    }
    function _rebuild() {
        entries = _raw.filter(e => !pins.some(p => _covers(p, e)));
        _search();
    }
    function _savePins() {
        pinFile.setText(JSON.stringify({ pins: pins.map(p => ({ key: p.key, src: p.src, kind: p.kind, preview: p.preview, ext: p.ext, size: p.size, w: p.w, h: p.h })) }, null, 2) + "\n");
    }
    function _loadPins(text: string) {
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            console.warn("portapapeles: fijadas.json roto:", e);
            return;
        }
        // lang-check: legacy-start
        const list = Array.isArray(data.pins) ? data.pins : (Array.isArray(data.fijadas) ? data.fijadas : []);
        // lang-check: legacy-end
        pins = list.filter(p => p && typeof p.key === "string" && /^f[a-z0-9]+$/.test(p.key) && typeof p.preview === "string" && ["text", "image", "secret"].indexOf(p.kind) >= 0 && (p.kind !== "image" || /^\w+$/.test(p.ext))).map(p => _pinEntry(p));
        _rebuild();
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
                out.push({ id: id, preview: preview, kind: "image", size: img[1], ext: img[2], w: Number(img[3]), h: Number(img[4]), masked: "", haystack: `imagen ${img[2]} ${img[3]}x${img[4]}` }); // i18n: no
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
        const all = pins.concat(entries);
        results = words.length === 0 ? all : Debug.measure("portapapeles.buscar", () => all.filter(e => words.every(w => e.haystack.indexOf(w) >= 0)));
        if (selected >= results.length)
            selected = Math.max(0, results.length - 1);
        scrollTo(offset);
        _follow();
    }
    onQueryChanged: {
        closeMenu();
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
        return `portapapeles=${open ? "on" : (loading ? "cargando" : "off")} monitor=${screenName || "-"} enfocado=${focusedOutput()} entradas=${entries.length} fijadas=${pins.length} menu=${menuIndex >= 0 ? menuIndex + ":" + (menuPinned ? "desfijar" : "fijar") : "-"} consulta="${query}" resultados=${results.length} seleccion=${selected} primera=${offset.toFixed(2)} actual=${c ? c.id + ":" + c.kind : "-"} miniaturas=${Object.keys(thumbs).length} confirmando=${confirmingWipe} animando=${animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} clicksAfuera=${outsideClicks} copiadas=${copies} ultima=${lastCopied || "-"} fijo=${pinCount} desfijo=${unpinCount} error=${lastError || "-"}`;
    }
    // Lo que se ve de cada resultado (los secretos, tapados; las fijadas, con "*").
    function list(): string {
        return results.map((e, i) => `${i === selected ? ">" : " "}${e.pinned ? "*" : " "} ${e.id} ${e.kind} ${e.kind === "secret" ? e.masked : e.preview}`).join("\n") || "vacío"; // i18n: no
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
                if (t !== "" && t.indexOf("please store something first") < 0) { // i18n: no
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
                root.lastError = `copiar terminó con código ${code}`; // i18n: no
                console.warn("portapapeles:", root.lastError);
            }
        }
    }
    Process {
        id: wiper
        command: ["bash", "-c", `cliphist wipe && rm -rf "$1"`, "portapapeles", root.tmpDir]
        onExited: code => {
            if (code !== 0) {
                root.lastError = `vaciar terminó con código ${code}`; // i18n: no
                console.warn("portapapeles:", root.lastError);
                lister.running = true;
            }
        }
    }
    Process {
        id: pinner
        onExited: code => {
            const p = root._pinning;
            root._pinning = null;
            if (!p)
                return;
            if (code !== 0) {
                root.lastError = `fijar terminó con código ${code}`; // i18n: no
                console.warn("portapapeles:", root.lastError);
                return;
            }
            root.pins = root.pins.concat([root._pinEntry(p)]);
            root.pinCount += 1;
            root._savePins();
            root._rebuild();
            const at = root.results.findIndex(r => r.id === p.key);
            if (at >= 0)
                root.select(at);
        }
    }
    Process {
        id: unpinner
        onExited: code => {
            if (root._dropping === "")
                return;
            if (code !== 0) {
                // No se pudo devolver a cliphist: sigue fijada.
                root._dropping = "";
                root.lastError = `desfijar terminó con código ${code}`; // i18n: no
                console.warn("portapapeles:", root.lastError);
                return;
            }
            lister.running = true;
        }
    }
    Process {
        id: pinMigrator
        command: ["sh", "-c", 'if [ ! -e "$1" ] && [ -d "$2" ]; then mkdir -p "$(dirname "$1")" && cp -a "$2" "$1"; fi', "sh", root.pinDir, root._legacyPinDir] // i18n: no
        running: root._pinEnv === ""
        onExited: root._pinDirReady = true
    }
    FileView {
        id: pinFile
        path: root._pinDirReady ? (root.pinDir + "/pins.json") : ""
        // Sin fijadas todavía no hay archivo: no es un error.
        printErrors: false
        onLoaded: {
            if (path === "")
                return;
            root._loadPins(text());
        }
        onLoadFailed: error => {
            if (path === "")
                return;
            if (error === FileViewError.FileNotFound && !root._legacyPinTried) {
                root._legacyPinTried = true;
                legacyPinFile.path = root.pinDir + "/fijadas.json"; // lang-check: no
                return;
            }
            if (error !== FileViewError.FileNotFound)
                console.warn("portapapeles: no se pudo leer pins.json:", FileViewError.toString(error));
        }
        onSaveFailed: error => console.warn("portapapeles: no se pudo guardar pins.json:", FileViewError.toString(error)) // i18n: no
    }
    FileView {
        id: legacyPinFile
        path: ""
        printErrors: false
        onLoaded: {
            if (path === "")
                return;
            root._loadPins(text());
            root._savePins();
        }
        onLoadFailed: error => {
            if (path === "")
                return;
            if (error !== FileViewError.FileNotFound)
                console.warn("clipboard: could not read legacy pins:", FileViewError.toString(error)); // i18n: no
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

    Component.onCompleted: Debug.register(root)
}
