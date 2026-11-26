#!/usr/bin/env python3
"""Chequeo de traducciones de Lamna (determinista, sin dependencias).

Uso:
    python3 i18n/check.py                 # todo el repo: detalle + resumen
    python3 i18n/check.py configuracion   # sólo esas carpetas
    python3 i18n/check.py --resumen       # sólo el conteo por carpeta

Lista, por carpeta:
  - texto: literales en QML/JS que parecen texto visible y no pasan por
    I18n.tr / trn / trc / mark (heurística: tienen un espacio, una letra con
    tilde o empiezan con mayúscula; ver `looks_visible`).
  - falta: claves usadas en I18n.* sin entrada en algún idioma de
    i18n/<idioma>/*.js (el inglés es la clave misma: nunca falta).
  - mal: traducciones con otros {marcadores} que el original, un trn sin
    las dos formas, o un archivo de idioma que I18n.qml no importa.
  - sobra: entradas de un idioma que ningún QML usa (en su carpeta).

Lo que no es interfaz (nombres propios, comandos, respuestas de IPC, logs)
se silencia con `// i18n: no` al final de la línea, un bloque entre
`// i18n: off` y `// i18n: on`, o el archivo entero con `// i18n: no` en sus
primeras 5 líneas. Los *Ipc.qml no se miran (responden a la terminal). Sale con 1 si algo da distinto de 0.
"""

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
I18N = os.path.join(ROOT, "i18n")
# Carpetas que no son del shell de Quickshell o no se publican como UI.
SKIP_DIRS = {"docs", "i18n", ".git", "fonts", "backdrops", "examples", "systemd", "node_modules"}
FUNCS = ("tr", "trn", "trc", "mark")
MARK_OFF = "i18n: no"


# --- lexer mínimo de QML/JS: strings y comentarios ---------------------------

def lex(src):
    """Devuelve (strings, comments): strings = [(inicio, fin, texto, quote)].

    Un template literal entra entero (con sus `${...}` en el texto) y,
    además, los strings de adentro de cada `${...}` entran por separado.
    """
    out, comments = [], []
    n = len(src)

    def code(i, stop_brace):
        """Lee código desde i; con stop_brace, hasta la `}` que lo cierra."""
        depth = 0
        while i < n:
            c = src[i]
            if c == "/" and src.startswith("//", i):
                j = src.find("\n", i)
                j = n if j < 0 else j
                comments.append((i, j))
                i = j
            elif c == "/" and src.startswith("/*", i):
                j = src.find("*/", i + 2)
                j = n if j < 0 else j + 2
                comments.append((i, j))
                i = j
            elif c in "\"'":
                j, buf = i + 1, []
                while j < n and src[j] != c and src[j] != "\n":
                    if src[j] == "\\" and j + 1 < n:
                        buf.append(src[j:j + 2])
                        j += 2
                        continue
                    buf.append(src[j])
                    j += 1
                out.append((i, j + 1, "".join(buf), c))
                i = j + 1
            elif c == "`":
                i = template(i)
            elif c == "{":
                depth += 1
                i += 1
            elif c == "}":
                if stop_brace and depth == 0:
                    return i + 1
                depth -= 1
                i += 1
            else:
                i += 1
        return i

    def template(i):
        j = i + 1
        while j < n and src[j] != "`":
            if src[j] == "\\":
                j += 2
            elif src.startswith("${", j):
                j = code(j + 2, True)
            else:
                j += 1
        out.append((i, j + 1, src[i + 1:j], "`"))
        return j + 1

    code(0, False)
    out.sort()
    return out, comments


def unescape(s):
    try:
        return json.loads('"' + s.replace('"', '\\"').replace("\\'", "'").replace('\\\\"', '\\"') + '"')
    except Exception:
        return s


CALL_RE = re.compile(r"I18n\s*\.\s*(tr|trn|trc|mark)\s*\(\s*$")


def i18n_role(src, strings, k):
    """Si el string k es argumento de I18n.*, devuelve (func, índice de arg)."""
    start = strings[k][0]
    before = src[max(0, start - 200):start]
    m = CALL_RE.search(before)
    if m:
        return m.group(1), 0
    # segundo argumento (trn: plural; trc: texto): `I18n.trn("a", ` antes.
    if k > 0:
        ps, pe = strings[k - 1][0], strings[k - 1][1]
        between = src[pe:start]
        if re.fullmatch(r"\s*,\s*", between):
            m = CALL_RE.search(src[max(0, ps - 200):ps])
            if m and m.group(1) in ("trn", "trc"):
                return m.group(1), 1
    return None


IDENT_RE = re.compile(r"^[a-z0-9_.\-:/#@%+]*$")
SKIP_LINE_RE = re.compile(r"^\s*(import |pragma |console\.|objectName:|namespace:|WlrLayershell\.namespace|\.pragma|//@)|\blastError\s*=")
TECH_RE = re.compile(r"^(#[0-9a-fA-F]{3,8}|[\w.-]+\.(qml|js|json|py|sh|svg|png|oga|wav|frag|qsb|css|txt|toml|desktop)|https?://\S+|file:/\S+|/\S*|~/\S*|\$\S+|qrc:\S*|[A-Z][A-Z0-9_]+|[A-Z][a-z]+[A-Z]\w*)$")


SVG_RE = re.compile(r"^[MmLlHhVvCcSsQqTtAaZz0-9 .,\-]+$")
DATEFMT_RE = re.compile(r"^[dMyhHmszapAPt :.,/\-']+$")
STATUS_RE = re.compile(r"\w=\S|^uso: |^ok: ")


UNITS = {"s", "ms", "min", "h", "d", "%", "hz", "ghz", "k", "b", "kb", "mb", "gb", "tb", "px", "fps", "x", "×", "·", "-", "/", ":", "+", "vrr"}


def looks_visible(text, spaced=None):
    t = text.strip()
    # Sólo números y unidades (`${ms} ms`, `${a} × ${b} · ${hz} Hz`): no es texto.
    if all(w.lower() in UNITS or not re.search(r"[A-Za-zÁÉÍÓÚÑáéíóúñü]", w) for w in (spaced or t).split()):
        return False
    if not t or not re.search(r"[A-Za-zÁÉÍÓÚÑáéíóúñü]", t):
        return False
    if SVG_RE.match(t) and t[0] in "Mm" or DATEFMT_RE.match(t) or STATUS_RE.search(t):
        return False
    if TECH_RE.match(t):
        return False
    if IDENT_RE.match(t):
        return False
    return bool(re.search(r"\s", t) or re.search(r"[ÁÉÍÓÚÑáéíóúñü¿¡]", t) or t[0].isupper())


def line_of(src, pos):
    return src.count("\n", 0, pos) + 1


def in_command(src, pos):
    """El string está dentro de `command: [ ... ]` o un exec/startDetached."""
    head = src[max(0, pos - 600):pos]
    m = None
    for m in re.finditer(r"(command|exec|startDetached|execDetached|environment)\s*[:(]\s*\[", head):
        pass
    if not m:
        return False
    rest = head[m.end():]
    return rest.count("[") >= rest.count("]")


# --- diccionarios -------------------------------------------------------------

def load_tables():
    """{idioma: {archivo: {clave: valor}}} + errores de formato."""
    tables, errors = {}, []
    if not os.path.isdir(I18N):
        return tables, errors
    i18n_qml = open(os.path.join(I18N, "I18n.qml"), encoding="utf-8").read()
    for lang in sorted(os.listdir(I18N)):
        d = os.path.join(I18N, lang)
        if not os.path.isdir(d) or lang.startswith("_") or lang == "__pycache__":
            continue
        tables[lang] = {}
        for f in sorted(os.listdir(d)):
            if not f.endswith(".js"):
                continue
            rel = f"i18n/{lang}/{f}"
            text = open(os.path.join(d, f), encoding="utf-8").read()
            m = re.search(r"var\s+strings\s*=\s*(\{.*\})\s*;?\s*$", text, re.S)
            try:
                data = json.loads(m.group(1)) if m else None
            except json.JSONDecodeError as e:
                data = None
                errors.append((rel, 0, f"no es JSON válido ({e})"))
            if data is None:
                if m is None:
                    errors.append((rel, 0, "falta `var strings = { ... };`"))
                continue
            tables[lang][f[:-3]] = data
            if f'"{lang}/{f}"' not in i18n_qml:
                errors.append((rel, 0, "I18n.qml no lo importa"))
    return tables, errors


PH_RE = re.compile(r"\{(\w+)\}")


def placeholders(s):
    return sorted(set(PH_RE.findall(s)))


# --- recorrido ---------------------------------------------------------------

def folder_of(rel):
    return rel.split("/", 1)[0] if "/" in rel else "(raíz)"


def scan():
    found = []  # (carpeta, archivo, línea, texto)
    used = {}   # clave -> {"func": ..., "plural": ..., "where": [(carpeta, archivo, línea)]}
    for dirpath, dirnames, filenames in os.walk(ROOT):
        rel_dir = os.path.relpath(dirpath, ROOT)
        top = rel_dir.split(os.sep)[0]
        if top in SKIP_DIRS or (rel_dir != "." and any(p.startswith(".") for p in rel_dir.split(os.sep))):
            dirnames[:] = []
            continue
        dirnames.sort()
        for f in sorted(filenames):
            if not (f.endswith(".qml") or f.endswith(".js")) or f.endswith("Ipc.qml"):
                continue
            path = os.path.join(dirpath, f)
            rel = os.path.relpath(path, ROOT)
            src = open(path, encoding="utf-8", errors="replace").read()
            if MARK_OFF in "\n".join(src.splitlines()[:5]):
                continue
            strings, _ = lex(src)
            lines = src.splitlines()
            # Bloques apagados: de `// i18n: off` a `// i18n: on` (un IpcHandler
            # dentro de un archivo de interfaz, por ejemplo).
            off, skip = set(), False
            for idx, l in enumerate(lines, 1):
                if "i18n: off" in l:
                    skip = True
                elif "i18n: on" in l:
                    skip = False
                if skip:
                    off.add(idx)
            for k, (s, e, raw, q) in enumerate(strings):
                ln = line_of(src, s)
                line = lines[ln - 1] if ln - 1 < len(lines) else ""
                role = i18n_role(src, strings, k)
                text = unescape(raw) if q != "`" else raw
                if role:
                    func, idx = role
                    if q == "`" and "${" in raw:
                        found.append((folder_of(rel), rel, ln, f"clave con ${{}}: usar {{marcadores}}: {raw[:60]}"))
                        continue
                    key = text
                    if func == "trc":
                        if idx == 0:
                            continue  # el contexto
                        prev = unescape(strings[k - 1][2])
                        key = prev + "\u0004" + text
                    if func == "trn" and idx == 1:
                        continue  # la forma plural: va con la singular
                    u = used.setdefault(key, {"func": func, "where": []})
                    if func == "trn":
                        u["func"] = "trn"
                        if k + 1 < len(strings):
                            u["plural"] = unescape(strings[k + 1][2])
                    u["where"].append((folder_of(rel), rel, ln))
                    continue
                if MARK_OFF in line or ln in off or SKIP_LINE_RE.match(line):
                    continue
                if in_command(src, s):
                    continue
                if q != "`":
                    visible = looks_visible(text)
                else:
                    flat = re.sub(r"\$\{.*?\}+", "x", raw, flags=re.S)
                    visible = looks_visible(flat, re.sub(r"\$\{.*?\}+", " x ", raw, flags=re.S))
                if visible:
                    found.append((folder_of(rel), rel, ln, text.replace("\n", "\\n")[:80]))
    return found, used


def main(argv):
    summary_only = "--resumen" in argv
    only = [a.rstrip("/") for a in argv if not a.startswith("--")]
    tables, fmt_errors = load_tables()
    found, used = scan()

    problems = []  # (tipo, carpeta, archivo, línea, texto)
    for folder, rel, ln, text in found:
        problems.append(("texto", folder, rel, ln, text))
    for rel, ln, msg in fmt_errors:
        folder = rel.split("/")[-1][:-3]
        problems.append(("mal", folder, rel, ln, msg))
    for lang, files in sorted(tables.items()):
        merged = {}
        for fname, data in files.items():
            for k, v in data.items():
                merged[k] = v
        for key, u in sorted(used.items()):
            v = merged.get(key)
            folder, rel, ln = u["where"][0]
            shown = key.replace("\u0004", " | ")
            if v is None:
                problems.append(("falta", folder, rel, ln, f"[{lang}] {shown}"))
                continue
            src_ph = placeholders(key.split("\u0004")[-1] + " " + u.get("plural", ""))
            if u["func"] == "trn":
                if not (isinstance(v, list) and len(v) == 2 and all(isinstance(x, str) for x in v)):
                    problems.append(("mal", folder, rel, ln, f"[{lang}] {shown}: trn necesita [singular, plural]"))
                    continue
                got = placeholders(" ".join(v))
            else:
                if not isinstance(v, str):
                    problems.append(("mal", folder, rel, ln, f"[{lang}] {shown}: tiene que ser un texto"))
                    continue
                got = placeholders(v)
            if got != src_ph:
                problems.append(("mal", folder, rel, ln, f"[{lang}] {shown}: marcadores {got} ≠ {src_ph}"))
        # Lo que sobra: claves del archivo <carpeta>.js que nadie usa.
        for fname, data in files.items():
            for k in data:
                if k not in used:
                    problems.append(("sobra", fname, f"i18n/{lang}/{fname}.js", 0, k.replace("\u0004", " | ")))

    if only:
        problems = [p for p in problems if p[1] in only]

    problems.sort(key=lambda p: (p[1], p[2], p[3], p[0]))
    if not summary_only:
        for kind, folder, rel, ln, text in problems:
            print(f"{rel}:{ln}: {kind}: {text}")
        if problems:
            print()
    counts = {}
    for kind, folder, *_ in problems:
        c = counts.setdefault(folder, {"texto": 0, "falta": 0, "mal": 0, "sobra": 0})
        c[kind] += 1
    for folder in only:
        counts.setdefault(folder, {"texto": 0, "falta": 0, "mal": 0, "sobra": 0})
    print(f"{'carpeta':<16}{'texto':>7}{'falta':>7}{'mal':>6}{'sobra':>7}")
    total = 0
    for folder in sorted(counts):
        c = counts[folder]
        n = sum(c.values())
        total += n
        print(f"{folder:<16}{c['texto']:>7}{c['falta']:>7}{c['mal']:>6}{c['sobra']:>7}")
    print(f"{'total':<16}{total:>7}")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
