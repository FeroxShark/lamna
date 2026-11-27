#!/usr/bin/env python3
"""Lamna translation check (deterministic, no dependencies).

Usage:
    python3 i18n/check.py                 # whole repo: detail + summary
    python3 i18n/check.py settings        # only those folders
    python3 i18n/check.py --summary       # only the count per folder

Lists, per folder:
  - text: literals in QML/JS that look like visible text and do not go through
    I18n.tr / trn / trc / mark (heuristic: they have a space, an accented
    letter or start with a capital; see `looks_visible`).
  - missing: keys used in I18n.* with no entry in some language of
    i18n/<language>/*.js (English is the key itself: never missing).
  - bad: translations with other {placeholders} than the original, a trn
    without both forms, or a language file that I18n.qml does not import.
  - extra: entries of a language that no QML uses (in its folder).
  - script: Spanish literals in the .py/.sh the shell runs (what they print or
    notify ends up on screen: it has to be English, translated by the QML),
    and a "yes" purpose of dependencies.sh that services/Dependencies.qml does
    not mark. Spanish is detected like rename_check.py does (accents, inverted punctuation or two
    Spanish stopwords): a short line without either ("no contesta") slips
    through. Docstrings and comments are not looked at.

What is not interface (proper names, commands, IPC replies, logs) is silenced
with `// i18n: no` at the end of the line, a block between `// i18n: off` and
`// i18n: on`, or the whole file with `// i18n: no` in its first 5 lines (in
.py/.sh, `# i18n: no` on the line or in the first 5, and the lang-check legacy
blocks of rename_check.py). The
*Ipc.qml files are not looked at (they answer the terminal). Exits with 1 if
anything is not 0.
"""

import ast
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
I18N = os.path.join(ROOT, "i18n")
# Folders that are not part of the Quickshell shell or are not published as UI.
SKIP_DIRS = {"docs", "i18n", ".git", "fonts", "backdrops", "examples", "systemd", "node_modules"}
FUNCS = ("tr", "trn", "trc", "mark")
MARK_OFF = "i18n: no"


# --- minimal QML/JS lexer: strings and comments ------------------------------

def lex(src):
    """Returns (strings, comments): strings = [(start, end, text, quote)].

    A template literal goes in whole (with its `${...}` in the text) and the
    strings inside each `${...}` also go in separately.
    """
    out, comments = [], []
    n = len(src)

    def code(i, stop_brace):
        """Reads code from i; with stop_brace, up to the closing `}`."""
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
    """If string k is an I18n.* argument, returns (func, arg index)."""
    start = strings[k][0]
    before = src[max(0, start - 200):start]
    m = CALL_RE.search(before)
    if m:
        return m.group(1), 0
    # second argument (trn: plural; trc: text): `I18n.trn("a", ` before it.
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
    # Numbers and units only (`${ms} ms`, `${a} × ${b} · ${hz} Hz`): not text.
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
    """The string is inside `command: [ ... ]` or an exec/startDetached."""
    head = src[max(0, pos - 600):pos]
    m = None
    for m in re.finditer(r"(command|exec|startDetached|execDetached|environment)\s*[:(]\s*\[", head):
        pass
    if not m:
        return False
    rest = head[m.end():]
    return rest.count("[") >= rest.count("]")


# --- scripts (.py / .sh) -------------------------------------------------------

def script_kind(path):
    """"py", "sh" or None, by extension or shebang."""
    ext = os.path.splitext(path)[1]
    if ext in (".py", ".sh"):
        return ext[1:]
    if ext:
        return None
    with open(path, "rb") as f:
        first = f.readline(80)
    if not first.startswith(b"#!"):
        return None
    return "py" if b"python" in first else "sh" if b"sh" in first else None


def script_strings(src, kind, rn):
    """[(line, text)] of the string literals, without Python docstrings."""
    if kind == "sh":
        return [(ln, text) for ln, text, _ in rn.lex_shell(src)[1]]
    tree = ast.parse(src)
    docs = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Expr) and isinstance(node.value, ast.Constant):
            docs.add(id(node.value))
    return [(n.lineno, n.value) for n in ast.walk(tree)
            if isinstance(n, ast.Constant) and isinstance(n.value, str) and id(n) not in docs]


def scan_scripts():
    sys.path.insert(0, I18N)
    import rename_check as rn  # the Spanish detector and the shell lexer

    found = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        rel_dir = os.path.relpath(dirpath, ROOT)
        top = rel_dir.split(os.sep)[0]
        # sddm/ is the greeter and its installer: Spanish lives in its Strings.js.
        if top in SKIP_DIRS or (rel_dir != "." and any(p.startswith(".") for p in rel_dir.split(os.sep))):
            dirnames[:] = []
            continue
        dirnames.sort()
        for f in sorted(filenames):
            path = os.path.join(dirpath, f)
            if not os.path.isfile(path):
                continue
            kind = script_kind(path)
            if not kind:
                continue
            rel = os.path.relpath(path, ROOT)
            src = open(path, encoding="utf-8", errors="replace").read()
            lines = src.splitlines()
            if MARK_OFF in "\n".join(lines[:5]):
                continue
            ignored = rn.compute_ignored_lines(lines)
            for ln, text in script_strings(src, kind, rn):
                line = lines[ln - 1] if ln - 1 < len(lines) else ""
                if ln in ignored or MARK_OFF in line:
                    continue
                if rn.is_spanish_prose(text, []):
                    found.append((folder_of(rel), rel, ln, text.replace("\n", "\\n")[:80]))
    return found


def unmarked_purposes():
    """The "yes" purposes of dependencies.sh that the notice cannot translate."""
    try:
        sh = open(os.path.join(ROOT, "dependencies.sh"), encoding="utf-8").read()
        qml = open(os.path.join(ROOT, "services", "Dependencies.qml"), encoding="utf-8").read()
    except OSError:
        return []
    marked = {json.loads('"' + m + '"') for m in re.findall(r'I18n\.mark\("((?:[^"\\]|\\.)*)"\)', qml)}
    found = []
    for ln, line in enumerate(sh.splitlines(), 1):
        c = line.split("|")
        if len(c) == 4 and c[2] == "yes" and c[3] not in marked:
            found.append(("(root)", "dependencies.sh", ln, f"not marked in Dependencies.qml: {c[3]}"))
    return found


# --- dictionaries -------------------------------------------------------------

def load_tables():
    """{language: {file: {key: value}}} + format errors."""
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
                errors.append((rel, 0, f"not valid JSON ({e})"))
            if data is None:
                if m is None:
                    errors.append((rel, 0, "missing `var strings = { ... };`"))
                continue
            tables[lang][f[:-3]] = data
            if f'"{lang}/{f}"' not in i18n_qml:
                errors.append((rel, 0, "I18n.qml does not import it"))
    return tables, errors


PH_RE = re.compile(r"\{(\w+)\}")


def placeholders(s):
    return sorted(set(PH_RE.findall(s)))


# --- walk --------------------------------------------------------------------

def folder_of(rel):
    return rel.split("/", 1)[0] if "/" in rel else "(root)"


def scan():
    found = []  # (folder, file, line, text)
    used = {}   # key -> {"func": ..., "plural": ..., "where": [(folder, file, line)]}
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
            # Blocks turned off: from `// i18n: off` to `// i18n: on` (an IpcHandler
            # inside an interface file, for example).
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
                        found.append((folder_of(rel), rel, ln, f"key with ${{}}: use {{placeholders}}: {raw[:60]}"))
                        continue
                    key = text
                    if func == "trc":
                        if idx == 0:
                            continue  # the context
                        prev = unescape(strings[k - 1][2])
                        key = prev + "\u0004" + text
                    if func == "trn" and idx == 1:
                        continue  # the plural form: goes with the singular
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
    summary_only = "--summary" in argv or "--resumen" in argv  # lang-check: no
    only = [a.rstrip("/") for a in argv if not a.startswith("--")]
    tables, fmt_errors = load_tables()
    found, used = scan()

    problems = []  # (kind, folder, file, line, text)
    for folder, rel, ln, text in found:
        problems.append(("text", folder, rel, ln, text))
    for folder, rel, ln, text in scan_scripts() + unmarked_purposes():
        problems.append(("script", folder, rel, ln, text))
    for rel, ln, msg in fmt_errors:
        folder = rel.split("/")[-1][:-3]
        problems.append(("bad", folder, rel, ln, msg))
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
                problems.append(("missing", folder, rel, ln, f"[{lang}] {shown}"))
                continue
            src_ph = placeholders(key.split("\u0004")[-1] + " " + u.get("plural", ""))
            if u["func"] == "trn":
                if not (isinstance(v, list) and len(v) == 2 and all(isinstance(x, str) for x in v)):
                    problems.append(("bad", folder, rel, ln, f"[{lang}] {shown}: trn needs [singular, plural]"))
                    continue
                got = placeholders(" ".join(v))
            else:
                if not isinstance(v, str):
                    problems.append(("bad", folder, rel, ln, f"[{lang}] {shown}: must be a string"))
                    continue
                got = placeholders(v)
            if got != src_ph:
                problems.append(("bad", folder, rel, ln, f"[{lang}] {shown}: placeholders {got} ≠ {src_ph}"))
        # Extra entries: keys of the <folder>.js file that nobody uses.
        for fname, data in files.items():
            for k in data:
                if k not in used:
                    problems.append(("extra", fname, f"i18n/{lang}/{fname}.js", 0, k.replace("\u0004", " | ")))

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
        c = counts.setdefault(folder, {"text": 0, "missing": 0, "bad": 0, "extra": 0, "script": 0})
        c[kind] += 1
    for folder in only:
        counts.setdefault(folder, {"text": 0, "missing": 0, "bad": 0, "extra": 0, "script": 0})
    print(f"{'folder':<16}{'text':>7}{'missing':>9}{'bad':>6}{'extra':>7}{'script':>8}")
    total = 0
    for folder in sorted(counts):
        c = counts[folder]
        n = sum(c.values())
        total += n
        print(f"{folder:<16}{c['text']:>7}{c['missing']:>9}{c['bad']:>6}{c['extra']:>7}{c['script']:>8}")
    print(f"{'total':<16}{total:>7}")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
