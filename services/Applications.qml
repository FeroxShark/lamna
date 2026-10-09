pragma Singleton

import QtQuick
import Quickshell
import qs.debug
import qs.motion

// Las apps instaladas (archivos .desktop) y la búsqueda difusa del launcher.
//
//     Applications.search("fire", 8)   → [{ id, name, generic, icon, ... }, ...]
//     Applications.launch(app)         → uwsm app -- <id>.desktop
//     Applications.launchId(id)        lo mismo por id de .desktop (sin ".desktop")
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

    // DesktopEntries avisa una vez por directorio que termina de leer (unas
    // veinte veces al arrancar): se espera a que se calme y se indexa una
    // sola vez. Cada reindexado cuesta unos milisegundos en el hilo de UI.
    readonly property int settleMs: 100
    onEntriesChanged: settle.restart()
    Component.onCompleted: rebuild()

    Timer {
        id: settle
        interval: root.settleMs
        onTriggered: root.rebuild()
    }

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
                    // Tal cual lo da DesktopEntries: el nombre del archivo sin
                    // el ".desktop" (org.telegram.desktop.desktop da
                    // "org.telegram.desktop"). No se le saca nada más.
                    id: e.id,
                    name: e.name,
                    generic: e.genericName,
                    comment: e.comment,
                    icon: e.icon,
                    // Ruta del ícono en el tema, resuelta por iconOf(): ver ahí.
                    iconPath: undefined,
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

    // Ruta del ícono de `app` en el tema. Quickshell.iconPath recorre el
    // tema en disco la primera vez que ve cada nombre (2 a 3 ms por ícono,
    // 56 apps = unos 160 ms): hacerlo al indexar trababa la entrada del
    // shell. Se resuelve a pedido, una vez por app, y `warm` va adelantando
    // el resto de a poquitos mientras nada se mueve, así para cuando se abre
    // el launcher ya está todo resuelto.
    function iconOf(app: var): string {
        if (app.iconPath === undefined)
            app.iconPath = Debug.mide("apps.icono", () => Quickshell.iconPath(app.icon, true));
        return app.iconPath;
    }

    // Ícono de una ventana por su clase (class / initialClass de Hyprland, o
    // el app id de Wayland): el .desktop que DesktopEntries le adivina
    // (heuristicLookup: id, nombre, StartupWMClass) y, si no hay, un ícono
    // genérico del tema. "" si el tema tampoco lo tiene (la vista dibuja un
    // punto). Mismo costo que iconOf, misma caché: se resuelve una vez por
    // clase y desde un handler, nunca desde un binding.
    readonly property string genericIcon: "application-x-executable"
    property var _classIcons: ({})
    function iconForClass(klass: string): string {
        if (_classIcons[klass] === undefined) {
            _classIcons[klass] = Debug.mide("apps.iconoClase", () => {
                const entry = klass !== "" ? DesktopEntries.heuristicLookup(klass) : null;
                const name = entry?.icon || "";
                return name !== "" ? Quickshell.iconPath(name, genericIcon) : Quickshell.iconPath(genericIcon, true);
            });
        }
        return _classIcons[klass];
    }

    // Íconos por tick del precalentado y cadencia. Un ícono frío puede
    // tardar 15 ms (la primera vez que se recorre un directorio del tema):
    // de a uno, y solo con todos los resortes quietos.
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

    // El comando exacto con el que se lanza una app por su id de .desktop
    // (el de DesktopEntries, sin ".desktop"). Único lugar del shell que arma
    // un `uwsm app`: uwsm toma un argumento que termina en ".desktop" como
    // nombre de archivo, así que el sufijo se agrega siempre, aunque el id
    // ya termine en ".desktop" (Telegram: org.telegram.desktop.desktop;
    // pasarle "org.telegram.desktop" daba "Desktop entry not found").
    function commandFor(id: string): var {
        return ["uwsm", "app", "--", id + ".desktop"];
    }
    function launchCommand(app: var): var {
        return commandFor(app.id);
    }

    // Lanza la app como unidad de uwsm (Exec y Terminal= los resuelve uwsm).
    function launch(app: var) {
        launchId(app.id);
    }
    // Lo mismo, por id de .desktop (el hint desktop-entry de una
    // notificación, una unit de inicio): "" no hace nada.
    function launchId(id: string) {
        if (id !== "")
            Quickshell.execDetached(commandFor(id));
    }
}
