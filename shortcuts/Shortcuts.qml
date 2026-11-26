pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.debug
import qs.i18n

// Live shortcut sheet: a searchable list of the shortcuts Hyprland really has,
// grouped by category. The view is ShortcutsWindow (one layer per
// monitor, mapped from startup); the IPC is ShortcutsIpc.
//
//     Shortcuts.toggle("")     opens on the focused monitor, or closes
//     Shortcuts.query        what was typed; `hitInfo` says which match
//
// Shortcuts aren't written here: overview/shortcuts.py reads them from
// ~/.config/hypr/hyprland.lua (with each one's own settings in
// ~/.config/shell/shortcuts.toml) in a separate process, at startup and each time
// the file changes (FileView watches the file; a Timer merges the
// changes in a row). Opening reads nothing: the list is already there.
//
// Search: every word must appear (keys, name,
// description or category), ignoring case and accents; "+" doesn't
// count ("super shift s" and "super + shift + s" are the same). Each card
// says what to highlight: the spans of the name that match (`ranges`) and which
// key chips match (`hits`).
Singleton {
    id: root

    property bool open: false
    // Monitor donde está (o estuvo) abierta; se conserva al cerrar para que
    // la salida se vea ahí.
    property string screenName: ""
    property string query: ""

    // Each one: { keys, label, name, desc, cat, icon, app, haystack }.
    property var entries: []
    // What matches the search: by the shortcut's keys ("Super + K"),
    // { ranges: spans of the name to highlight, descRanges: those of the
    // description, hits: which key chips to highlight }. A shortcut that doesn't match isn't here. The view has one
    // card per shortcut (always the same ones) and only shows the ones here.
    property var hitInfo: ({})
    // How many match per category, and how many each one has unfiltered
    // (the panel's height comes from this: it doesn't move when searching).
    property var counts: ({})
    property var totals: ({})
    // How many shortcuts match the search.
    property int matches: 0
    property bool loaded: false
    property string lastError: ""
    property int reads: 0
    property int opens: 0
    property int outsideClicks: 0

    // The file that is read and watched. SHELL_SHORTCUTS_FILE (run.sh) changes it
    // to test with another one.
    readonly property string _luaEnv: Quickshell.env("SHELL_SHORTCUTS_FILE") || Quickshell.env("SHELL_ATAJOS_ARCHIVO") || "" // lang-check: no
    readonly property string luaPath: _luaEnv || Quickshell.env("HOME") + "/.config/hypr/hyprland.lua"
    readonly property string script: Quickshell.shellPath("overview/shortcuts.py")

    // Category names that the user's config overrides (shortcuts.py).
    property var catNames: ({})
    readonly property var categories: [
        { id: "shell", name: catNames.shell ?? I18n.tr("Shell"), icon: "widgets" },
        { id: "windows", name: catNames.windows ?? I18n.tr("Windows"), icon: "select_window" },
        { id: "voice", name: catNames.voice ?? I18n.tr("Voice"), icon: "graphic_eq" },
        { id: "utilities", name: catNames.utilities ?? I18n.tr("Utilities"), icon: "build" }
    ]

    // The view is asked to move the list (px; the IPC and the keys).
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
            lastError = `shortcuts.py did not return JSON: ${e}`; // i18n: no
            console.warn("Shortcuts:", lastError);
            return;
        }
        const names = data?.categories ?? {};
        data = data?.shortcuts;
        if (!Array.isArray(data)) {
            lastError = "shortcuts.py did not return a list"; // i18n: no
            return;
        }
        // Only when they change: reassigning rebuilds the view's sections.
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

    // A string without accents or capitals, the same length as the original
    // (normalized letter by letter), to mark the spans that match.
    function _flat(s: string): string {
        let out = "";
        for (const c of s) {
            const n = _norm(c);
            out += n.length === 1 ? n : c.toLowerCase();
        }
        return out;
    }

    // Spans [from, to) of `text` where any word appears.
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
        return `open=${open} monitor=${screenName} shortcuts=${entries.length} matches=${matches} query="${query}" loaded=${loaded} reads=${reads} opens=${opens} outsideClicks=${outsideClicks} error=${lastError}`;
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

    // Spam test (SMOOTHNESS §11): opens and closes `perSecond` times per
    // second, for `seconds`.
    readonly property string spamName: "shortcuts"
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
                    console.warn("Shortcuts:", text.trim());
            }
        }
        onExited: code => {
            if (code !== 0)
                root.lastError = `shortcuts.py exited with code ${code}`; // i18n: no
            if (root._again) {
                root._again = false;
                root.refresh();
            }
        }
    }

    // hyprland.lua changes (by hand, or Hyprland reloads it): it's read again,
    // merging the changes in a row.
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
