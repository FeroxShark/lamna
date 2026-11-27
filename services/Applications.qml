pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.debug
import qs.motion

// The installed apps (.desktop files) and the launcher's fuzzy search.
//
//     Applications.search("fire", 8)   → [{ id, name, generic, icon, ... }, ...]
//     Applications.launch(app)         → uwsm app -- <id>.desktop
//     Applications.launchId(id)        the same by .desktop id (without ".desktop")
//
// The list comes from Quickshell's DesktopEntries (XDG_DATA_DIRS and
// ~/.local/share/applications, without NoDisplay or Hidden) and is indexed
// at startup and every time it changes: no file is read at the moment of
// opening or typing. The search is synchronous and runs on the UI thread:
// with a few hundred apps it takes under 1 ms (measured with Debug.mide).
Singleton {
    id: root

    readonly property var entries: DesktopEntries.applications.values
    // Index: one row per app, with the texts already normalized.
    property var index: []
    readonly property int count: index.length
    readonly property bool ready: index.length > 0

    // Weight of each field in the score: the name rules.
    readonly property real weightName: 1.0
    readonly property real weightGeneric: 0.7
    readonly property real weightKeyword: 0.6
    readonly property real weightExec: 0.5

    // DesktopEntries notifies once per directory it finishes reading (about
    // twenty times at startup): wait for it to calm down and index just once.
    // Each reindex costs a few milliseconds on the UI thread.
    readonly property int settleMs: 100
    onEntriesChanged: settle.restart()
    Component.onCompleted: rebuild()

    Timer {
        id: settle
        interval: root.settleMs
        onTriggered: root.rebuild()
    }

    // Lowercase and without accents: "Calculadora" and "calculadora" are the
    // same.
    function normalize(s: string): string {
        return (s ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
    }

    function rebuild() {
        Debug.measure("apps.indexar", () => {
            const rows = [];
            for (const e of entries) {
                if (!e || e.noDisplay)
                    continue;
                const cmd = e.command.length > 0 ? e.command[0] : (e.execString ?? "").split(" ")[0];
                const exec = cmd.split("/").pop();
                rows.push({
                    entry: e,
                    // Exactly as DesktopEntries gives it: the file name without ".desktop"
                    // (org.telegram.desktop.desktop gives "org.telegram.desktop"). Nothing else
                    // is stripped.
                    id: e.id,
                    name: e.name,
                    generic: e.genericName,
                    comment: e.comment,
                    icon: e.icon,
                    // Path of the icon in the theme, resolved by iconOf(): see there.
                    iconPath: undefined,
                    iconName: "",
                    iconPending: false,
                    exec: exec,
                    nName: normalize(e.name),
                    nGeneric: normalize(e.genericName),
                    nKeywords: e.keywords.map(normalize),
                    nExec: normalize(exec)
                });
            }
            rows.sort((a, b) => a.nName.localeCompare(b.nName));
            index = rows;
        });
        _warmAt = 0;
        warm.restart();
    }

    // Path of `app`'s icon in the theme, or "" if it has none (the view draws
    // the generic one). Quickshell.iconPath walks the theme on disk the first
    // time it sees each name (2 to 3 ms per icon, 56 apps = about 160 ms): doing
    // it while indexing stalled the shell's entry. It is resolved on demand,
    // once per app, and `warm` gets ahead with the rest little by little while
    // nothing is moving, so by the time the launcher opens everything is
    // already resolved.
    //
    // What Qt doesn't find is also searched on disk, in another process
    // (`finder`): meanwhile the app carries `iconPending`, and on return
    // `iconsResolved` fires so the view asks again.
    signal iconsResolved()
    function iconOf(app: var): string {
        if (app.iconPath === undefined)
            app.iconPath = Debug.measure("apps.icono", () => _resolveIcon(app));
        return app.iconPath;
    }

    // The `Icon=` of a .desktop is a theme name, but an absolute path is also
    // valid, and some leave the extension ("app.png"): Qt resolves neither by
    // name.
    readonly property var iconExtension: /\.(png|svg|xpm)$/i
    function _fileUrl(path: string): string {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }
    function _resolveIcon(app: var): string {
        const icon = app.icon ?? "";
        if (icon === "")
            return "";
        if (icon.startsWith("/"))
            return _fileUrl(icon);
        app.iconName = icon.replace(iconExtension, "");
        const path = Quickshell.iconPath(app.iconName, true);
        if (path === "") {
            app.iconPending = true;
            _wanted[app.iconName] = true;
            ask.restart();
        }
        return path;
    }

    // Qt reads the icon theme only once: with an icon-theme.cache in the folder
    // (Steam generates it in ~/.local/share/icons/hicolor) it trusts the cache
    // it read at startup and also remembers every "does not exist", so the icon
    // of an app installed with the shell already running does not appear until
    // it restarts. services/icons.py looks at the real disk, off the UI thread;
    // names are gathered for `settleMs` and go in a single run.
    readonly property string iconScript: Quickshell.shellPath("services/icons.py")
    property var _wanted: ({})
    Timer {
        id: ask
        interval: root.settleMs
        onTriggered: {
            const names = Object.keys(root._wanted);
            if (finder.running || names.length === 0)
                return;
            root._wanted = {};
            finder.names = names;
            finder.command = ["python3", root.iconScript].concat(names);
            finder.running = true;
        }
    }
    Process {
        id: finder

        property var names: []
        stdout: StdioCollector {
            onStreamFinished: {
                let found = {};
                try {
                    found = JSON.parse(text);
                } catch (e) {
                    console.warn("apps: iconos.py:", e);
                }
                root._iconsFound(finder.names, found);
            }
        }
    }
    function _iconsFound(names: var, found: var) {
        for (const row of index) {
            if (!row.iconPending || !names.includes(row.iconName))
                continue;
            row.iconPending = false;
            if (found[row.iconName])
                row.iconPath = _fileUrl(found[row.iconName]);
        }
        iconsResolved();
        if (Object.keys(_wanted).length > 0)
            ask.restart();
    }

    // For `ipc call launcher icons`: the apps left with the generic one and the
    // ones that came from disk. Resolves the missing ones (slow: diagnostics
    // only).
    function describeIcons(): string {
        const none = [], disk = [], pending = [];
        for (const row of index) {
            const path = iconOf(row);
            const line = `${row.id} (${row.name}) Icon=${row.icon}`;
            if (row.iconPending)
                pending.push(line);
            else if (path === "")
                none.push(line);
            else if (path.startsWith("file://") && !row.icon.startsWith("/"))
                disk.push(`${line} -> ${path}`);
        }
        const block = (title, list) => `${title} (${list.length})${list.map(l => "\n  " + l).join("")}`;
        return [`apps: ${index.length}`, block("no icon", none), block("from disk", disk), block("searching", pending)].join("\n"); // i18n: no
    }

    // Icon of a window by its class (Hyprland's class / initialClass, or the
    // Wayland app id): the .desktop DesktopEntries guesses for it
    // (heuristicLookup: id, name, StartupWMClass) and, if none, a generic theme
    // icon. "" if the theme lacks that too (the view draws a dot). Same cost as
    // iconOf, same cache: resolved once per class and from a handler, never
    // from a binding.
    readonly property string genericIcon: "application-x-executable"
    property var _classIcons: ({})
    function iconForClass(klass: string): string {
        if (_classIcons[klass] === undefined) {
            _classIcons[klass] = Debug.measure("apps.iconoClase", () => {
                const entry = klass !== "" ? DesktopEntries.heuristicLookup(klass) : null;
                const name = entry?.icon || "";
                return name !== "" ? Quickshell.iconPath(name, genericIcon) : Quickshell.iconPath(genericIcon, true);
            });
        }
        return _classIcons[klass];
    }

    // App name of a window by its class: that of the same .desktop as
    // iconForClass and, if none, the class as is. Same rule: once per class and
    // from a handler, never from a binding.
    property var _classNames: ({})
    function nameForClass(klass: string): string {
        if (_classNames[klass] === undefined) {
            _classNames[klass] = Debug.measure("apps.nombreClase", () => {
                const entry = klass !== "" ? DesktopEntries.heuristicLookup(klass) : null;
                return entry?.name || klass;
            });
        }
        return _classNames[klass];
    }

    // Icons per warm-up tick and the cadence. A cold icon can take 15 ms (the
    // first time a theme directory is walked): one at a time, and only with all
    // springs still.
    readonly property int warmBatch: 1
    readonly property int warmTickMs: 16
    property int _warmAt: 0
    Timer {
        id: warm
        interval: root.warmTickMs
        repeat: true
        onTriggered: {
            if (Motion.busy)
                return;
            for (let n = 0; n < root.warmBatch && root._warmAt < root.index.length; root._warmAt++)
                if (root.index[root._warmAt].iconPath === undefined) {
                    root.iconOf(root.index[root._warmAt]);
                    n++;
                }
            if (root._warmAt >= root.index.length)
                stop();
        }
    }

    // Score of `q` (already normalized, without spaces) against `text`; 0 = no
    // match. Equal > starts with > a word starts with > contains > subsequence
    // (the letters appear in order, with gaps).
    function matchScore(q: string, text: string): real {
        if (text === "" || q === "")
            return 0;
        if (text === q)
            return 100;
        const at = text.indexOf(q);
        if (at === 0)
            return 90;
        if (at > 0)
            return /[\s\-_.\/]/.test(text[at - 1]) ? 80 : 60;
        // Subsequence: rewards consecutive letters and those starting a word.
        let ti = 0;
        let score = 0;
        let prev = -2;
        for (let qi = 0; qi < q.length; qi++) {
            const found = text.indexOf(q[qi], ti);
            if (found < 0)
                return 0;
            if (found === prev + 1)
                score += 3;
            else if (found === 0 || /[\s\-_.\/]/.test(text[found - 1]))
                score += 2;
            else
                score += 1;
            prev = found;
            ti = found + 1;
        }
        // Between 10 and 50 depending on how compact the match was.
        const spread = prev - (text.indexOf(q[0]));
        return Math.max(10, Math.min(50, 10 + score * 40 / (q.length * 3) - spread * 0.5));
    }

    // Score of an app for the query (several words: all have to match in some
    // field, and they add up).
    function score(row: var, words: var): real {
        let total = 0;
        for (const w of words) {
            let best = matchScore(w, row.nName) * weightName;
            best = Math.max(best, matchScore(w, row.nGeneric) * weightGeneric);
            best = Math.max(best, matchScore(w, row.nExec) * weightExec);
            for (const k of row.nKeywords)
                best = Math.max(best, matchScore(w, k) * weightKeyword);
            if (best === 0)
                return 0;
            total += best;
        }
        // Same match: the shortest name wins.
        return total - row.nName.length * 0.05;
    }

    // The `limit` best for `query`. Empty: the first ones by name.
    function search(query: string, limit: int): var {
        const words = normalize(query).split(/\s+/).filter(w => w !== "");
        if (words.length === 0)
            return index.slice(0, limit);
        const scored = [];
        for (const row of index) {
            const s = score(row, words);
            if (s > 0)
                scored.push({ row: row, s: s });
        }
        scored.sort((a, b) => b.s - a.s || a.row.nName.localeCompare(b.row.nName));
        return scored.slice(0, limit).map(x => x.row);
    }

    // The exact command that launches an app by its .desktop id (the
    // DesktopEntries one, without ".desktop"). The only place in the shell that
    // builds a `uwsm app`: uwsm takes an argument ending in ".desktop" as a file
    // name, so the suffix is always appended, even if the id already ends in
    // ".desktop" (Telegram: org.telegram.desktop.desktop; passing it
    // "org.telegram.desktop" gave "Desktop entry not found").
    function commandFor(id: string): var {
        return ["uwsm", "app", "--", id + ".desktop"];
    }
    function launchCommand(app: var): var {
        return commandFor(app.id);
    }

    // Launches the app as a uwsm unit (uwsm resolves Exec and Terminal=).
    function launch(app: var) {
        launchId(app.id);
    }
    // The same, by .desktop id (the desktop-entry hint of a notification, an
    // autostart unit): "" does nothing.
    function launchId(id: string) {
        if (id !== "")
            Quickshell.execDetached(commandFor(id));
    }
}
