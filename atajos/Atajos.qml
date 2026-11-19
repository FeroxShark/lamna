pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.debug

// Hoja de atajos en vivo: lista buscable de los atajos que de verdad tiene
// Hyprland, agrupados por categoría. La vista es AtajosWindow (una capa por
// monitor, mapeada desde el arranque); el IPC, AtajosIpc.
//
//     Atajos.toggle("")      abre en el monitor enfocado o cierra
//     Atajos.query           lo que se escribió; `rows` es lo que coincide
//
// Los atajos no se escriben acá: los lee overview/atajos.py de
// ~/.config/hypr/hyprland.lua en un proceso aparte, al arrancar y cada vez
// que el archivo cambia (FileView vigila el archivo; un Timer junta los
// cambios seguidos). Abrir no lee nada: la lista ya está.
//
// Buscar: todas las palabras tienen que aparecer (teclas, nombre,
// descripción o categoría), sin distinguir mayúsculas ni tildes; "+" no
// cuenta ("super shift s" y "super + shift + s" son lo mismo).
Singleton {
    id: root

    property bool open: false
    // Monitor donde está (o estuvo) abierta; se conserva al cerrar para que
    // la salida se vea ahí.
    property string screenName: ""
    property string query: ""

    // Cada una: { keys, label, desc, cat, haystack }.
    property var entries: []
    // Lo que se ve: encabezados de categoría ({ kind: "cat", name, n }) y
    // filas ({ kind: "row", keys, label, desc }), en orden.
    property var rows: []
    // Cuántos atajos coinciden con la búsqueda.
    property int matches: 0
    property bool loaded: false
    property string lastError: ""
    property int reads: 0
    property int opens: 0
    property int outsideClicks: 0

    // El archivo que se lee y se vigila. SHELL_ATAJOS_ARCHIVO (run.sh) lo
    // cambia para probar con otro.
    readonly property string luaPath: Quickshell.env("SHELL_ATAJOS_ARCHIVO") || Quickshell.env("HOME") + "/.config/hypr/hyprland.lua"
    readonly property string script: Quickshell.shellPath("overview/atajos.py")

    readonly property var categories: [
        { id: "shell", name: "Shell" },
        { id: "ventanas", name: "Ventanas" },
        { id: "voz", name: "Voz y Shark" },
        { id: "utilidades", name: "Utilidades" }
    ]

    // La vista pide mover la lista (px; el IPC y las teclas).
    signal scrolled(real px)

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || "HDMI-A-1");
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
            lastError = `atajos.py no devolvió JSON: ${e}`;
            console.warn("Atajos:", lastError);
            return;
        }
        if (!Array.isArray(data)) {
            lastError = "atajos.py no devolvió una lista";
            return;
        }
        const catName = {};
        for (const c of categories)
            catName[c.id] = c.name;
        entries = data.map(e => ({
                    keys: e.keys ?? "",
                    label: e.label ?? "",
                    desc: e.desc ?? "",
                    cat: e.cat ?? "utilidades",
                    haystack: _norm(`${e.keys} ${e.label} ${e.desc} ${catName[e.cat] ?? ""}`)
                }));
        lastError = "";
        loaded = true;
        reads += 1;
        _search();
    }

    function _search() {
        const words = _norm(query).split(/[\s+]+/).filter(w => w !== "");
        const hit = words.length === 0 ? entries : entries.filter(e => words.every(w => e.haystack.indexOf(w) >= 0));
        const out = [];
        for (const c of categories) {
            const inCat = hit.filter(e => e.cat === c.id);
            if (inCat.length === 0)
                continue;
            out.push({ kind: "cat", name: c.name, n: inCat.length });
            for (const e of inCat)
                out.push({ kind: "row", keys: e.keys, label: e.label, desc: e.desc });
        }
        matches = hit.length;
        rows = out;
    }
    onQueryChanged: _search()

    function scrollBy(px: real) {
        scrolled(px);
    }

    function describe(): string {
        return `abierta=${open} monitor=${screenName} atajos=${entries.length} coinciden=${matches} consulta="${query}" cargados=${loaded} lecturas=${reads} aperturas=${opens} clicksAfuera=${outsideClicks} error=${lastError}`;
    }
    function list(): string {
        return rows.map(r => r.kind === "cat" ? `[${r.name}] ${r.n}` : `  ${r.keys}  —  ${r.label}${r.desc !== "" ? `  (${r.desc})` : ""}`).join("\n");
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
                root.lastError = `atajos.py terminó con código ${code}`;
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
        Debug.registrar(root);
    }
}
