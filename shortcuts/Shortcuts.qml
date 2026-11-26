pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.debug
import qs.i18n

// Hoja de atajos en vivo: lista buscable de los atajos que de verdad tiene
// Hyprland, agrupados por categoría. La vista es AtajosWindow (una capa por
// monitor, mapeada desde el arranque); el IPC, AtajosIpc.
//
//     Atajos.toggle("")      abre en el monitor enfocado o cierra
//     Atajos.query           lo que se escribió; `hitInfo` dice cuáles coinciden
//
// Los atajos no se escriben acá: los lee overview/atajos.py de
// ~/.config/hypr/hyprland.lua (con lo propio de cada uno en
// ~/.config/shell/atajos.toml) en un proceso aparte, al arrancar y cada vez
// que el archivo cambia (FileView vigila el archivo; un Timer junta los
// cambios seguidos). Abrir no lee nada: la lista ya está.
//
// Buscar: todas las palabras tienen que aparecer (teclas, nombre,
// descripción o categoría), sin distinguir mayúsculas ni tildes; "+" no
// cuenta ("super shift s" y "super + shift + s" son lo mismo). Cada tarjeta
// trae qué resaltar: los tramos del nombre que coinciden (`ranges`) y qué
// fichas de teclas coinciden (`hits`).
Singleton {
    id: root

    property bool open: false
    // Monitor donde está (o estuvo) abierta; se conserva al cerrar para que
    // la salida se vea ahí.
    property string screenName: ""
    property string query: ""

    // Cada una: { keys, label, name, desc, cat, icon, app, haystack }.
    property var entries: []
    // Lo que coincide con la búsqueda: por teclas del atajo ("Super + K"),
    // { ranges: tramos del nombre a resaltar, descRanges: los de la
    // descripción, hits: qué fichas de teclas resaltar }. Un atajo que no coincide no está. La vista tiene una
    // tarjeta por atajo (siempre las mismas) y solo muestra las que están acá.
    property var hitInfo: ({})
    // Cuántos coinciden por categoría, y cuántos tiene cada una sin filtrar
    // (el alto del panel sale de esto: no se mueve al buscar).
    property var counts: ({})
    property var totals: ({})
    // Cuántos atajos coinciden con la búsqueda.
    property int matches: 0
    property bool loaded: false
    property string lastError: ""
    property int reads: 0
    property int opens: 0
    property int outsideClicks: 0

    // El archivo que se lee y se vigila. SHELL_ATAJOS_ARCHIVO (run.sh) lo
    // cambia para probar con otro.
    readonly property string _luaEnv: Quickshell.env("SHELL_SHORTCUTS_FILE") || Quickshell.env("SHELL_ATAJOS_ARCHIVO") || "" // lang-check: no
    readonly property string luaPath: _luaEnv || Quickshell.env("HOME") + "/.config/hypr/hyprland.lua"
    readonly property string script: Quickshell.shellPath("overview/shortcuts.py")

    // Nombres de categoría que pisa la config del usuario (atajos.py).
    property var catNames: ({})
    readonly property var categories: [
        { id: "shell", name: catNames.shell ?? I18n.tr("Shell"), icon: "widgets" },
        { id: "windows", name: catNames.windows ?? I18n.tr("Windows"), icon: "select_window" },
        { id: "voice", name: catNames.voice ?? I18n.tr("Voice"), icon: "graphic_eq" },
        { id: "utilities", name: catNames.utilities ?? I18n.tr("Utilities"), icon: "build" }
    ]

    // La vista pide mover la lista (px; el IPC y las teclas).
    signal scrolled(real px)

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    function show(screen: string) {
        if (open)
            return;
        screenName = screen || focusedOutput();
        query = "";
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle(screen: string) {
        if (open)
            hide();
        else
            show(screen);
    }

    function refresh() {
        if (reader.running) {
            _again = true;
            return;
        }
        reader.running = true;
    }
    property bool _again: false

    function _norm(s: string): string {
        return s.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
    }

    function _adopt(text: string) {
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            lastError = `atajos.py did not return JSON: ${e}`; // i18n: no
            console.warn("Atajos:", lastError);
            return;
        }
        const names = data?.categories ?? {};
        data = data?.shortcuts;
        if (!Array.isArray(data)) {
            lastError = "atajos.py did not return a list"; // i18n: no
            return;
        }
        // Solo si cambian: reasignar rearma las secciones de la vista.
        if (JSON.stringify(names) !== JSON.stringify(catNames))
            catNames = names;
        const catName = {};
        for (const c of categories)
            catName[c.id] = c.name;
        entries = data.map(e => ({
                    keys: e.keys ?? "",
                    chips: (e.keys ?? "").split(" + "),
                    label: e.label ?? "",
                    name: (e.short ?? "") !== "" ? e.short : (e.label ?? ""),
                    desc: e.desc ?? "",
                    cat: e.cat ?? "utilities",
                    icon: e.icon ?? "keyboard",
                    app: e.app ?? "",
                    haystack: _norm(`${e.keys} ${e.label} ${e.short ?? ""} ${e.desc} ${catName[e.cat] ?? ""}`)
                }));
        const t = {};
        for (const e of entries)
            t[e.cat] = (t[e.cat] ?? 0) + 1;
        totals = t;
        lastError = "";
        loaded = true;
        reads += 1;
        _search();
    }

    // Una cadena sin tildes ni mayúsculas, del mismo largo que la original
    // (se normaliza letra por letra), para marcar los tramos que coinciden.
    function _flat(s: string): string {
        let out = "";
        for (const c of s) {
            const n = _norm(c);
            out += n.length === 1 ? n : c.toLowerCase();
        }
        return out;
    }

    // Tramos [desde, hasta) de `text` donde aparece alguna palabra.
    function _ranges(text: string, words: var): var {
        if (words.length === 0)
            return [];
        const flat = _flat(text);
        const marks = [];
        for (const w of words) {
            let from = 0;
            for (;;) {
                const at = flat.indexOf(w, from);
                if (at < 0)
                    break;
                marks.push([at, at + w.length]);
                from = at + w.length;
            }
        }
        marks.sort((a, b) => a[0] - b[0]);
        const merged = [];
        for (const m of marks) {
            const last = merged[merged.length - 1];
            if (last && m[0] <= last[1])
                last[1] = Math.max(last[1], m[1]);
            else
                merged.push(m);
        }
        return merged;
    }

    function _search() {
        const words = _norm(query).split(/[\s+]+/).filter(w => w !== "");
        const info = {};
        const n = {};
        let total = 0;
        for (const e of entries) {
            if (!words.every(w => e.haystack.indexOf(w) >= 0))
                continue;
            info[e.keys] = {
                ranges: _ranges(e.name, words),
                descRanges: _ranges(e.desc, words),
                hits: e.chips.map(k => words.some(w => _norm(k).indexOf(w) === 0))
            };
            n[e.cat] = (n[e.cat] ?? 0) + 1;
            total += 1;
        }
        counts = n;
        matches = total;
        hitInfo = info;
    }
    onQueryChanged: _search()

    function scrollBy(px: real) {
        scrolled(px);
    }

    function describe(): string {
        return `abierta=${open} monitor=${screenName} atajos=${entries.length} coinciden=${matches} consulta="${query}" cargados=${loaded} lecturas=${reads} aperturas=${opens} clicksAfuera=${outsideClicks} error=${lastError}`;
    }
    function list(): string {
        const lines = [];
        for (const c of categories) {
            const inCat = entries.filter(e => e.cat === c.id && hitInfo[e.keys] !== undefined);
            if (inCat.length === 0)
                continue;
            lines.push(`[${c.name}] ${inCat.length}`);
            for (const e of inCat)
                lines.push(`  ${e.keys}  —  ${e.label}${e.desc !== "" ? `  (${e.desc})` : ""}`);
        }
        return lines.join("\n");
    }

    // Spam test (SMOOTHNESS §11): abre y cierra `perSecond` veces por
    // segundo durante `seconds`.
    readonly property string spamName: "atajos"
    property int spamLeft: 0
    property real maxStep: 0
    property bool animating: false
    readonly property bool spamQuiet: !open && !animating
    property bool shown: false
    onShownChanged: {
        if (shown !== open) {
            if (shown)
                show("");
            else
                hide();
        }
    }
    onOpenChanged: shown = open
    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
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

    Process {
        id: reader

        command: ["python3", root.script, root.luaPath]
        stdout: StdioCollector {
            onStreamFinished: root._adopt(text)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("Atajos:", text.trim());
            }
        }
        onExited: code => {
            if (code !== 0)
                root.lastError = `atajos.py exited with code ${code}`; // i18n: no
            if (root._again) {
                root._again = false;
                root.refresh();
            }
        }
    }

    // Cambia hyprland.lua (a mano, o Hyprland lo recarga): se vuelve a leer,
    // juntando los cambios seguidos.
    FileView {
        path: root.luaPath
        watchChanges: true
        onFileChanged: debounce.restart()
    }
    Timer {
        id: debounce
        interval: 250
        onTriggered: root.refresh()
    }

    Component.onCompleted: {
        refresh();
        Debug.register(root);
    }
}
