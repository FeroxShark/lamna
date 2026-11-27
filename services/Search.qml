pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n

// What the launcher understands besides apps (Ferox 2026-11-10): calculator,
// unit conversion, emojis by name in Spanish and recently opened files. Each
// result is an object with `kind` ("calc", "unidad", "emoji", "archivo"),
// `name`, `generic`, `symbol` (or `glyph` for an emoji) and what it does when
// chosen (`copy` or `path`).
//
//     Search.results("12*3,5")       [{ kind: "calc", name: "42", … }]
//     Search.results("10 km en mi")  [{ kind: "unidad", name: "6,2137 mi", … }]
//     Search.results("fuego")        matching emojis and files
//     Search.run(item)               copies or opens (in another process)
//
// The emojis come from launcher/emojis.tsv (Unicode emoji-test + CLDR es
// names, generated once) and the files from recently-used.xbel, read by
// services/recent.py in another process at startup and every time it changes.
// The math is solved by our own parser (no eval) and takes microseconds: it
// runs on the same thread.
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
    // The ones that go after the apps.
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

    // --- Calculator -------------------------------------------------------

    // Numbers with decimal comma or point; + - * x × / ÷ ^ % and parentheses.
    // Only if there is at least one operator between two things: "42" is not math.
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
    // Recursive descent: expr = term (+|- term)*; term = pow ((*|/|%) pow)*;
    // pow = unary (^ pow)?; unary = -unary | atom; atom = number | (expr).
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
                    throw "parenthesis";  // i18n: no
                i++;
                return v;
            }
            const m = /^\d*\.?\d+(e[+-]?\d+)?|^\d+\./.exec(s.slice(i));
            if (!m)
                throw "number";  // i18n: no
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

    // --- Units --------------------------------------------------------------

    // Each unit: its magnitude and the factor to the base (m, g, l, B, s, m/s).
    // Temperature goes apart (it is not a factor).
    readonly property var units: ({
            mm: ["length", 0.001, "mm"], cm: ["length", 0.01, "cm"], m: ["length", 1, "m"], km: ["length", 1000, "km"],
            in: ["length", 0.0254, "in"], pulgada: ["length", 0.0254, "in"], pulgadas: ["length", 0.0254, "in"], // lang-check: no
            ft: ["length", 0.3048, "ft"], pie: ["length", 0.3048, "ft"], pies: ["length", 0.3048, "ft"],
            yd: ["length", 0.9144, "yd"], yarda: ["length", 0.9144, "yd"], yardas: ["length", 0.9144, "yd"],
            mi: ["length", 1609.344, "mi"], milla: ["length", 1609.344, "mi"], millas: ["length", 1609.344, "mi"],
            mg: ["weight", 0.001, "mg"], g: ["weight", 1, "g"], kg: ["weight", 1000, "kg"], t: ["weight", 1e6, "t"],
            lb: ["weight", 453.59237, "lb"], libra: ["weight", 453.59237, "lb"], libras: ["weight", 453.59237, "lb"], // lang-check: no
            oz: ["weight", 28.349523125, "oz"], onza: ["weight", 28.349523125, "oz"], onzas: ["weight", 28.349523125, "oz"], // lang-check: no
            ml: ["volume", 0.001, "ml"], l: ["volume", 1, "l"], litro: ["volume", 1, "l"], litros: ["volume", 1, "l"], // lang-check: no
            gal: ["volume", 3.785411784, "gal"], galon: ["volume", 3.785411784, "gal"], galones: ["volume", 3.785411784, "gal"], // lang-check: no
            b: ["data", 1, "B"], kb: ["data", 1e3, "kB"], mb: ["data", 1e6, "MB"], gb: ["data", 1e9, "GB"], tb: ["data", 1e12, "TB"],
            kib: ["data", 1024, "KiB"], mib: ["data", 1048576, "MiB"], gib: ["data", 1073741824, "GiB"], tib: ["data", 1099511627776, "TiB"],
            s: ["time", 1, "s"], seg: ["time", 1, "s"], segundos: ["time", 1, "s"], min: ["time", 60, "min"], minutos: ["time", 60, "min"], // lang-check: no
            h: ["time", 3600, "h"], hora: ["time", 3600, "h"], horas: ["time", 3600, "h"], dia: ["time", 86400, "d"], dias: ["time", 86400, "d"], d: ["time", 86400, "d"], // lang-check: no
            "km/h": ["speed", 1 / 3.6, "km/h"], kmh: ["speed", 1 / 3.6, "km/h"], mph: ["speed", 0.44704, "mph"], "m/s": ["speed", 1, "m/s"], nudos: ["speed", 0.514444, "kn"], kn: ["speed", 0.514444, "kn"], // lang-check: no
            c: ["temp", 0, "°C"], "°c": ["temp", 0, "°C"], celsius: ["temp", 0, "°C"], f: ["temp", 0, "°F"], "°f": ["temp", 0, "°F"], fahrenheit: ["temp", 0, "°F"], k: ["temp", 0, "K"], kelvin: ["temp", 0, "K"]
        })
    function _unit(name: string): var {
        return units[_fold(name)] ?? null;
    }
    // "10 km en mi", "10km a millas", "30 c en f", "5 gb to mb". lang-check: no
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

    // --- Emojis and files ---------------------------------------------------

    // First the one named like that, then those starting like that, those that
    // have it in the name and last those that only have it as a keyword; on equal
    // score, the Unicode order.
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
        return `emojis=${emojis.length} recent=${files.length} error=${lastError || "-"}`;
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
        // It does not read the file: it only reports that it changed.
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
        command: ["python3", "-I", Quickshell.shellPath("services/recent.py"), root.xbel]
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
