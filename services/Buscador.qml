pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n

// Lo que el launcher entiende además de las apps (Ferox 2026-11-10):
// calculadora, conversión de unidades, emojis por nombre en español y
// archivos abiertos hace poco. Cada resultado es un objeto con `kind`
// ("calc", "unidad", "emoji", "archivo"), `name`, `generic`, `symbol` (o
// `glyph` en un emoji) y lo que hace al elegirlo (`copy` o `path`).
//
//     Buscador.results("12*3,5")       [{ kind: "calc", name: "42", … }]
//     Buscador.results("10 km en mi")  [{ kind: "unidad", name: "6,2137 mi", … }]
//     Buscador.results("fuego")        emojis y archivos que matchean
//     Buscador.run(item)               copia o abre (en otro proceso)
//
// Los emojis salen de launcher/emojis.tsv (Unicode emoji-test + nombres de
// CLDR es, generado una vez) y los archivos de recently-used.xbel, leído por
// services/recientes.py en otro proceso al arrancar y cada vez que cambia.
// Las cuentas se resuelven con un parser propio (sin eval) y son
// microsegundos: van en el mismo hilo.
Singleton {
    id: root

    readonly property int maxEmojis: 8
    readonly property int maxFiles: 5
    property var emojis: []
    property var files: []
    property string lastError: ""

    function results(query: string): var {
        const q = query.trim();
        if (q === "")
            return [];
        const out = [];
        const u = unit(q);
        if (u)
            out.push(u);
        else {
            const c = calc(q);
            if (c)
                out.push(c);
        }
        return out;
    }
    // Los que van después de las apps.
    function tail(query: string): var {
        const words = _words(query);
        if (words.length === 0)
            return [];
        return emojiResults(words).concat(fileResults(words));
    }

    function run(item: var) {
        if (!item)
            return;
        if (item.copy !== undefined)
            Quickshell.execDetached(["wl-copy", "--", item.copy]);
        else if (item.path)
            Quickshell.execDetached(["gio", "open", item.path]);
    }

    function _words(q: string): var {
        return q.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").split(/\s+/).filter(w => w.length > 0);
    }
    function _fold(s: string): string {
        return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    }

    // --- Calculadora ------------------------------------------------------

    // Números con coma o punto decimal; + - * x × / ÷ ^ % y paréntesis.
    // Solo si hay al menos un operador entre dos cosas: "42" no es cuenta.
    function calc(q: string): var {
        if (!/^[\d\s.,+\-*/x×÷^%()]+$/.test(q) || !/\d/.test(q) || !/[\d)]\s*[+\-*/x×÷^%]\s*[\d(.,]|^\s*-|\)\s*\(/.test(q))
            return null;
        const comma = q.indexOf(",") >= 0;
        const v = _evaluate(q.replace(/,/g, ".").replace(/[x×]/g, "*").replace(/÷/g, "/"));
        if (v === null || !isFinite(v))
            return null;
        const text = _format(v, comma);
        return {
            kind: "calc",
            name: text,
            generic: I18n.tr("Calculator · Enter copies the result"),
            symbol: "calculate",
            copy: text
        };
    }
    function _format(v: real, comma: bool): string {
        let s = Math.abs(v) >= 1e15 || (Math.abs(v) < 1e-6 && v !== 0) ? v.toExponential(6) : String(Number(v.toPrecision(12)));
        return comma ? s.replace(".", ",") : s;
    }
    // Descenso recursivo: expr = term (+|- term)*; term = pow ((*|/|%) pow)*;
    // pow = unary (^ pow)?; unary = -unary | atom; atom = número | (expr).
    function _evaluate(src: string): var {
        let i = 0;
        const s = src.replace(/\s+/g, "");
        function peek() {
            return s[i];
        }
        function atom() {
            if (peek() === "(") {
                i++;
                const v = expr();
                if (peek() !== ")")
                    throw "paréntesis";  // i18n: no
                i++;
                return v;
            }
            const m = /^\d*\.?\d+(e[+-]?\d+)?|^\d+\./.exec(s.slice(i));
            if (!m)
                throw "número";  // i18n: no
            i += m[0].length;
            return parseFloat(m[0]);
        }
        function unary() {
            if (peek() === "-") {
                i++;
                return -unary();
            }
            if (peek() === "+") {
                i++;
                return unary();
            }
            return atom();
        }
        function pow() {
            const b = unary();
            if (peek() === "^") {
                i++;
                return Math.pow(b, pow());
            }
            return b;
        }
        function term() {
            let v = pow();
            while (peek() === "*" || peek() === "/" || peek() === "%") {
                const op = s[i++];
                const r = pow();
                v = op === "*" ? v * r : op === "/" ? v / r : v % r;
            }
            return v;
        }
        function expr() {
            let v = term();
            while (peek() === "+" || peek() === "-") {
                const op = s[i++];
                const r = term();
                v = op === "+" ? v + r : v - r;
            }
            return v;
        }
        try {
            const v = expr();
            return i === s.length ? v : null;
        } catch (e) {
            return null;
        }
    }

    // --- Unidades -----------------------------------------------------------

    // Cada unidad: su magnitud y el factor a la base (m, g, l, B, s, m/s).
    // La temperatura va aparte (no es un factor).
    readonly property var units: ({
            mm: ["largo", 0.001, "mm"], cm: ["largo", 0.01, "cm"], m: ["largo", 1, "m"], km: ["largo", 1000, "km"],
            in: ["largo", 0.0254, "in"], pulgada: ["largo", 0.0254, "in"], pulgadas: ["largo", 0.0254, "in"],
            ft: ["largo", 0.3048, "ft"], pie: ["largo", 0.3048, "ft"], pies: ["largo", 0.3048, "ft"],
            yd: ["largo", 0.9144, "yd"], yarda: ["largo", 0.9144, "yd"], yardas: ["largo", 0.9144, "yd"],
            mi: ["largo", 1609.344, "mi"], milla: ["largo", 1609.344, "mi"], millas: ["largo", 1609.344, "mi"],
            mg: ["peso", 0.001, "mg"], g: ["peso", 1, "g"], kg: ["peso", 1000, "kg"], t: ["peso", 1e6, "t"],
            lb: ["peso", 453.59237, "lb"], libra: ["peso", 453.59237, "lb"], libras: ["peso", 453.59237, "lb"],
            oz: ["peso", 28.349523125, "oz"], onza: ["peso", 28.349523125, "oz"], onzas: ["peso", 28.349523125, "oz"],
            ml: ["volumen", 0.001, "ml"], l: ["volumen", 1, "l"], litro: ["volumen", 1, "l"], litros: ["volumen", 1, "l"],
            gal: ["volumen", 3.785411784, "gal"], galon: ["volumen", 3.785411784, "gal"], galones: ["volumen", 3.785411784, "gal"],
            b: ["datos", 1, "B"], kb: ["datos", 1e3, "kB"], mb: ["datos", 1e6, "MB"], gb: ["datos", 1e9, "GB"], tb: ["datos", 1e12, "TB"],
            kib: ["datos", 1024, "KiB"], mib: ["datos", 1048576, "MiB"], gib: ["datos", 1073741824, "GiB"], tib: ["datos", 1099511627776, "TiB"],
            s: ["tiempo", 1, "s"], seg: ["tiempo", 1, "s"], segundos: ["tiempo", 1, "s"], min: ["tiempo", 60, "min"], minutos: ["tiempo", 60, "min"],
            h: ["tiempo", 3600, "h"], hora: ["tiempo", 3600, "h"], horas: ["tiempo", 3600, "h"], dia: ["tiempo", 86400, "d"], dias: ["tiempo", 86400, "d"], d: ["tiempo", 86400, "d"],
            "km/h": ["velocidad", 1 / 3.6, "km/h"], kmh: ["velocidad", 1 / 3.6, "km/h"], mph: ["velocidad", 0.44704, "mph"], "m/s": ["velocidad", 1, "m/s"], nudos: ["velocidad", 0.514444, "kn"], kn: ["velocidad", 0.514444, "kn"],
            c: ["temp", 0, "°C"], "°c": ["temp", 0, "°C"], celsius: ["temp", 0, "°C"], f: ["temp", 0, "°F"], "°f": ["temp", 0, "°F"], fahrenheit: ["temp", 0, "°F"], k: ["temp", 0, "K"], kelvin: ["temp", 0, "K"]
        })
    function _unit(name: string): var {
        return units[_fold(name)] ?? null;
    }
    // "10 km en mi", "10km a millas", "30 c en f", "5 gb to mb".
    function unit(q: string): var {
        const m = /^(-?[\d.,]+)\s*([^\s\d][^\s]*)\s+(?:en|a|to|in|->)\s+([^\s]+)$/i.exec(q);
        if (!m)
            return null;
        const comma = m[1].indexOf(",") >= 0;
        const n = parseFloat(m[1].replace(",", "."));
        const a = _unit(m[2]);
        const b = _unit(m[3]);
        if (isNaN(n) || !a || !b || a[0] !== b[0])
            return null;
        let v;
        if (a[0] === "temp") {
            const toC = { "°C": x => x, "°F": x => (x - 32) * 5 / 9, "K": x => x - 273.15 };
            const fromC = { "°C": x => x, "°F": x => x * 9 / 5 + 32, "K": x => x + 273.15 };
            v = fromC[b[2]](toC[a[2]](n));
        } else {
            v = n * a[1] / b[1];
        }
        const text = _format(Number(v.toPrecision(6)), comma);
        return {
            kind: "unidad",
            name: `${text} ${b[2]}`,
            generic: I18n.tr("{value} · Enter copies the number", { value: `${m[1]} ${a[2]}` }),
            symbol: "straighten",
            copy: text
        };
    }

    // --- Emojis y archivos ------------------------------------------------

    // Primero el que se llama así, después los que empiezan así, los que lo
    // tienen en el nombre y por último los que solo lo tienen de palabra
    // clave; a igual puntaje, el orden de Unicode.
    function emojiResults(words: var): var {
        const q = words.join(" ");
        const hits = [];
        const list = emojis;
        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            if (!words.every(w => e.hay.indexOf(w) >= 0))
                continue;
            const score = e.key === q ? 0 : e.key.startsWith(q) ? 1 : words.every(w => e.key.indexOf(w) >= 0) ? 2 : 3;
            hits.push({ e: e, score: score, i: i });
        }
        hits.sort((a, b) => a.score - b.score || a.i - b.i);
        return hits.slice(0, maxEmojis).map(h => ({
                    kind: "emoji",
                    name: h.e.name,
                    generic: I18n.tr("Emoji · Enter copies it"),
                    glyph: h.e.glyph,
                    copy: h.e.glyph
                }));
    }
    function fileResults(words: var): var {
        const out = [];
        const list = files;
        for (let i = 0; i < list.length && out.length < maxFiles; i++) {
            const f = list[i];
            if (words.every(w => f.hay.indexOf(w) >= 0))
                out.push({
                    kind: "archivo",
                    name: f.name,
                    generic: f.dir,
                    symbol: f.mime.startsWith("image/") ? "image" : f.mime.startsWith("video/") ? "movie" : f.mime.startsWith("audio/") ? "music_note" : f.mime === "application/pdf" ? "picture_as_pdf" : f.mime.startsWith("text/") ? "description" : "draft",
                    path: f.path
                });
        }
        return out;
    }

    function describe(): string {
        return `emojis=${emojis.length} recientes=${files.length} error=${lastError || "-"}`;
    }

    FileView {
        path: Quickshell.shellPath("launcher/emojis.tsv")
        blockLoading: false
        onLoaded: {
            const out = [];
            const lines = text().split("\n");
            for (let i = 0; i < lines.length; i++) {
                const p = lines[i].split("\t");
                if (p.length < 2)
                    continue;
                out.push({ glyph: p[0], name: p[1], key: root._fold(p[1]), hay: root._fold(p[1] + " " + (p[2] ?? "")) });
            }
            root.emojis = out;
        }
    }

    readonly property string xbel: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/recently-used.xbel"
    FileView {
        path: root.xbel
        watchChanges: true
        // No lee el archivo: solo avisa que cambió.
        preload: false
        onFileChanged: reread.restart()
    }
    Timer {
        id: reread

        interval: 500
        onTriggered: if (!reader.running) reader.running = true
    }
    Process {
        id: reader

        running: true
        command: ["python3", "-I", Quickshell.shellPath("services/recientes.py"), root.xbel]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.files = JSON.parse(text).map(f => Object.assign(f, { hay: root._fold(f.name) }));
                    root.lastError = "";
                } catch (e) {
                    root.lastError = `recientes: ${e}`;  // i18n: no
                }
            }
        }
    }
}
