pragma Singleton

import QtQuick
import Quickshell
import qs.debug

// Las apps instaladas (archivos .desktop) y la búsqueda difusa del launcher.
//
//     Applications.search("fire", 8)   → [{ id, name, generic, icon, ... }, ...]
//     Applications.launch(app)         → uwsm app -- <id>.desktop
//
// La lista sale de DesktopEntries de Quickshell (XDG_DATA_DIRS y
// ~/.local/share/applications, sin NoDisplay ni Hidden) y se indexa al
// arrancar y cada vez que cambia: en el momento de abrir o de escribir no se
// lee ningún archivo. La búsqueda es síncrona y corre en el hilo de UI: con
// unas cientos de apps tarda menos de 1 ms (se mide con Debug.mide).
Singleton {
    id: root

    readonly property var entries: DesktopEntries.applications.values
    // Índice: una fila por app, con los textos ya normalizados.
    property var index: []
    readonly property int count: index.length
    readonly property bool ready: index.length > 0

    // Peso de cada campo en el puntaje: el nombre manda.
    readonly property real weightName: 1.0
    readonly property real weightGeneric: 0.7
    readonly property real weightKeyword: 0.6
    readonly property real weightExec: 0.5

    onEntriesChanged: rebuild()
    Component.onCompleted: rebuild()

    // Minúsculas y sin acentos: "Calculadora" y "calculadora" son lo mismo.
    function normalize(s: string): string {
        return (s ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
    }

    function rebuild() {
        Debug.mide("apps.indexar", () => {
            const rows = [];
            for (const e of entries) {
                if (!e || e.noDisplay)
                    continue;
                const cmd = e.command.length > 0 ? e.command[0] : (e.execString ?? "").split(" ")[0];
                const exec = cmd.split("/").pop();
                rows.push({
                    entry: e,
                    id: e.id.endsWith(".desktop") ? e.id.slice(0, -".desktop".length) : e.id,
                    name: e.name,
                    generic: e.genericName,
                    comment: e.comment,
                    icon: e.icon,
                    // Resuelto acá, al indexar: buscarlo en el tema cuesta
                    // milisegundos la primera vez, y una fila del launcher
                    // cambia de app en medio de un scroll.
                    iconPath: Quickshell.iconPath(e.icon, true),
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
    }

    // Puntaje de `q` (ya normalizado, sin espacios) contra `text`; 0 = no
    // matchea. Igual > empieza con > una palabra empieza con > contiene >
    // subsecuencia (las letras aparecen en orden, con huecos).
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
        // Subsecuencia: premia letras seguidas y las que arrancan palabra.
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
        // Entre 10 y 50 según qué tan compacto quedó el match.
        const spread = prev - (text.indexOf(q[0]));
        return Math.max(10, Math.min(50, 10 + score * 40 / (q.length * 3) - spread * 0.5));
    }

    // Puntaje de una app para la consulta (varias palabras: todas tienen que
    // matchear en algún campo, y se suman).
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
        // A igual match, gana el nombre más corto.
        return total - row.nName.length * 0.05;
    }

    // Las `limit` mejores para `query`. Vacía: las primeras por nombre.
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

    // El comando exacto con el que se lanza una app.
    function launchCommand(app: var): var {
        return ["uwsm", "app", "--", app.id + ".desktop"];
    }

    // Lanza la app como unidad de uwsm (Exec y Terminal= los resuelve uwsm).
    function launch(app: var) {
        Quickshell.execDetached(launchCommand(app));
    }
}
