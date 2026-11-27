#!/usr/bin/env python3
# i18n: no  (pending: the sheet names and descriptions are still Spanish and key
# the user overrides of shortcuts.toml; translating them is its own task)
"""Keyboard shortcuts, read from hyprland.lua, for the shell's shortcut
sheet (shortcuts/, `ipc call shortcuts toggle`).

Usage: shortcuts.py [hyprland.lua]  ->  one JSON line
{"categories": {id: name}, "shortcuts": [{keys, label, desc, cat}]}.

Reads the top-level `hl.bind(...)` calls (not the ones in a submap, nor the
XF86 multimedia keys), each one with:

    keys    the readable keys ("Super + Shift + S")
    label   the short name: the known action's name (the shell's, the apps',
            close, fullscreen...) or, if there isn't one, the line's comment
            trimmed
    desc    the whole line comment (if it has none, the action's)
    cat     shell | windows | voice | utilities
    short   the name for the sheet's card, if the label is long
    icon    symbol (Material Symbols) that represents the action
    app     app icon name (freedesktop theme), if it's an app

The ones that come from a `for` (workspaces, arrows, Super+Alt+N) are
summarized in one line each. What can't be named doesn't appear. It runs in
another process, at startup and when the file changes (the shell watches
hyprland.lua).

Each one's own settings (which host is "the PC", names for its scripts,
texts and icons) live outside the repo, in ~/.config/shell/shortcuts.toml
(the old atajos.toml still works; SHELL_SHORTCUTS_CONFIG changes it).
Example: examples/shortcuts.toml.
"""
import json
import os
import re
import socket
import sys
import tomllib

path = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.config/hypr/hyprland.lua")

# lang-check: legacy-start
_env_cfg = os.environ.get("SHELL_SHORTCUTS_CONFIG") or os.environ.get("SHELL_ATAJOS_CONFIG")
if _env_cfg:
    config_path = _env_cfg
else:
    _cfg_dir = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    config_path = os.path.join(_cfg_dir, "shell/shortcuts.toml")
    if not os.path.exists(config_path):
        _legacy_cfg = os.path.join(_cfg_dir, "shell/atajos.toml")
        if os.path.exists(_legacy_cfg):
            config_path = _legacy_cfg
# lang-check: legacy-end
CONFIG = {}
try:
    with open(config_path, "rb") as fh:
        CONFIG = tomllib.load(fh)
except FileNotFoundError:
    pass
except (OSError, ValueError) as e:
    print(f"shortcuts.py: {config_path}: {e}", file=sys.stderr)

# The `if es_pc then ... end` blocks in the file only count on the hosts in
# `hosts_pc`; `variable_host` names the variable that overrides the hostname, if
# hyprland.lua uses one.
# lang-check: legacy-start
_host_var = CONFIG.get("host_var") or CONFIG.get("variable_host") or ""
_pc_hosts = CONFIG["pc_hosts"] if "pc_hosts" in CONFIG else CONFIG.get("hosts_pc", [])
CAT_ALIASES = {
    "ventanas": "windows",
    "voz": "voice",
    "utilidades": "utilities",
}
# lang-check: legacy-end


def normalize_cat(cat: str) -> str:
    return CAT_ALIASES.get(cat, cat) if cat else ""


HOST = os.environ.get(_host_var) or socket.gethostname()
IS_PC = HOST in _pc_hosts

# (regex over the action's code, name, description if the line has no
# comment, category). The first match wins; without a category it's inferred.
ACTIONS = [
    # The shell: `qs ... ipc call <target> <function>`
    (r"ipc call launcher", "Buscar apps", "Abre el buscador de apps que sale de la pastilla", "shell"),
    (r"ipc call (?:clipboard|portapapeles)", "Portapapeles", "Historial de lo que copiaste", "shell"),  # lang-check: no
    (r"ipc call (?:lock lock|bloqueo bloquear)", "Bloquear la pantalla", "Pantalla de bloqueo del shell, sin suspender", "shell"),  # lang-check: no
    (r"ipc call (?:capture text|captura texto)", "Leer el texto de la pantalla", "Elegís un área y copia el texto que lee", "shell"),  # lang-check: no
    (r"ipc call (?:capture|captura)", "Captura de pantalla", "Selector de área o ventana", "shell"),  # lang-check: no
    (r"ipc call (?:settings|configuracion)", "Configuración", "Ajustes del shell", "shell"),  # lang-check: no
    (r"ipc call (?:wallpapers|fondos)", "Fondos de pantalla", "Selector de fondos", "shell"),  # lang-check: no
    (r"ipc call colorpicker", "Selector de color", "Copia el hex del píxel que elijas", "shell"),
    (r"ipc call (?:recording|grabacion) region", "Grabar una región", "Elegís el área y graba", "shell"),  # lang-check: no
    (r"ipc call (?:recording|grabacion)", "Grabar la pantalla", "Graba el monitor enfocado; otra vez para parar", "shell"),  # lang-check: no
    (r"ipc call power", "Menú de apagado", "Apagar o reiniciar; pregunta antes", "shell"),
    (r"ipc call notifs", "Notificaciones", "Panel de notificaciones", "shell"),
    (r"ipc call (?:shortcuts|atajos)", "Atajos de teclado", "Esta hoja", "shell"),  # lang-check: no
    (r"restart shell\.service", "Reiniciar el shell", "Por si se cayó o se colgó", "shell"),
    # Windows and workspaces
    (r"grim -g", "Captura de una región a un archivo", "Guarda en Imágenes/Screenshots y copia la imagen", "utilities"),
    (r"window\.close\(", "Cerrar la ventana", "", "windows"),
    (r"window\.kill\(", "Forzar el cierre", "", "windows"),
    (r"kill -TERM", "Finalizar tarea", "Para la app colgada: pide cerrar y, a los 2 s, la mata", "windows"),
    (r'fullscreen\(\{\s*mode\s*=\s*"fullscreen"', "Pantalla completa", "", "windows"),
    (r'fullscreen\(\{\s*mode\s*=\s*"maximized"', "Maximizar", "", "windows"),
    (r"window\.float\(", "Ventana flotante", "Pasa la ventana a flotante y de vuelta", "windows"),
    (r"window\.pin\(", "Fijar en todos los workspaces", "", "windows"),
    (r"window\.center\(", "Centrar la flotante", "", "windows"),
    (r"window\.drag\(", "Mover la ventana", "Mantené el atajo y arrastrá", "windows"),
    (r"window\.resize\(\)", "Cambiar el tamaño", "Mantené el atajo y arrastrá", "windows"),
    (r'layout\("togglesplit"\)', "Partir al revés", "Cambia el corte entre horizontal y vertical", "windows"),
    (r'submap\("resize"\)', "Modo tamaño", "Flechas para agrandar o achicar; Enter o Esc salen", "windows"),
    (r"ciclar\(true\)", "Ventana siguiente", "La trae al frente", "windows"),
    (r"ciclar\(false\)", "Ventana anterior", "La trae al frente", "windows"),
    (r'focus\(\{\s*monitor\s*=\s*"l"', "Foco al monitor de la izquierda", "", "windows"),
    (r'focus\(\{\s*monitor\s*=\s*"r"', "Foco al monitor de la derecha", "", "windows"),
    (r'move\(\{\s*monitor\s*=\s*"l"', "Mandar la ventana al monitor de la izquierda", "", "windows"),
    (r'move\(\{\s*monitor\s*=\s*"r"', "Mandar la ventana al monitor de la derecha", "", "windows"),
    (r"ws_scroll\(-1\)", "Workspace siguiente", "Sin salir del bloque del monitor", "windows"),
    (r"ws_scroll\(1\)", "Workspace anterior", "Sin salir del bloque del monitor", "windows"),
    (r"toggle_special", "Terminal flotante", "Muestra o esconde la terminal flotante", "windows"),
]

# Apps: `app("command ...")` or the first word of a known exec_cmd.
APPS = [
    (r"kitty", "Terminal", "Abre kitty"),
    (r"google-chrome", "Navegador", "Abre Chrome"),
    (r"firefox", "Navegador", "Abre Firefox"),
    (r"dolphin", "Archivos", "Abre Dolphin"),
    (r"pavucontrol", "Volumen y dispositivos", "Abre pavucontrol"),
]

# What the line's comment gets wrong for a shortcut sheet
# (`[override]` in the config): keys -> (name, description).
OVERRIDES = {}

# Short name for the card when the label is long (the whole label
# is still what gets searched and what the tooltip shows).
SHORT_NAMES = {
    "Captura de una región a un archivo": "Región a archivo",
    "Foco al monitor de la izquierda": "Foco al monitor ←",
    "Foco al monitor de la derecha": "Foco al monitor →",
    "Mandar la ventana al monitor de la izquierda": "Ventana al monitor ←",
    "Mandar la ventana al monitor de la derecha": "Ventana al monitor →",
    "Mover la ventana al workspace del monitor": "Ventana al ws. del monitor",
    "Mover la ventana al workspace": "Ventana al workspace",
    "Fijar en todos los workspaces": "Fijar en todos",
    "Leer el texto de la pantalla": "Leer texto",
    "Volumen y dispositivos": "Volumen",
    "Ir al workspace del monitor": "Workspace del monitor",
    "Bloquear la pantalla": "Bloquear pantalla",
}

# Symbol (Material Symbols Rounded) by shortcut name.
ICONS = {
    "Terminal": "terminal", "Navegador": "public", "Archivos": "folder",
    "Volumen y dispositivos": "volume_up", "Captura de pantalla": "screenshot_region",
    "Atajos de teclado": "keyboard", "Portapapeles": "content_paste",
    "Bloquear la pantalla": "lock", "Fondos de pantalla": "wallpaper",
    "Selector de color": "colorize", "Grabar la pantalla": "videocam",
    "Grabar una región": "crop_free", "Reiniciar el shell": "restart_alt",
    "Cerrar la ventana": "close", "Forzar el cierre": "cancel", "Finalizar tarea": "block",
    "Pantalla completa": "fullscreen", "Maximizar": "crop_square",
    "Ventana flotante": "picture_in_picture", "Fijar en todos los workspaces": "push_pin",
    "Centrar la flotante": "center_focus_strong", "Partir al revés": "vertical_split",
    "Ventana siguiente": "flip_to_front", "Ventana anterior": "flip_to_back",
    "Modo tamaño": "tune", "Cambiar el tamaño": "aspect_ratio", "Mover la ventana": "drag_pan",
    "Foco al monitor de la izquierda": "west", "Foco al monitor de la derecha": "east",
    "Mandar la ventana al monitor de la izquierda": "arrow_left_alt",
    "Mandar la ventana al monitor de la derecha": "arrow_right_alt",
    "Workspace siguiente": "navigate_next", "Workspace anterior": "navigate_before",
    "Terminal flotante": "call_to_action", "Menú de apagado": "power_settings_new",
    "Notificaciones": "notifications", "Configuración": "settings",
    "Buscar apps": "search", "Asomar la barra": "visibility",
    "Captura de una región a un archivo": "photo_camera",
    "Leer el texto de la pantalla": "document_scanner",
    "Ir al workspace": "dashboard", "Mover la ventana al workspace": "input",
    "Ir al workspace del monitor": "dashboard",
    "Mover la ventana al workspace del monitor": "input",
    "Mover el foco": "open_with",
}
APP_ICONS = {
    "Terminal": "kitty", "Archivos": "org.kde.dolphin", "Volumen y dispositivos": "pavucontrol",
    "Navegador": "firefox",
}

# Special keys that come out without `mod`.
SPECIAL_KEYS = {
    "F19": ("Super (toque corto)", "Buscar apps", "Abre el buscador de apps que sale de la pastilla", "shell"),
    "Super_L": ("Super (mantener)", "Asomar la barra", "Con Super apretada la pastilla se muestra; a los 0,5 s, la vista de workspaces", "shell"),
}

KEY_NAMES = {
    "Return": "Enter",
    "Space": "Espacio",
    "grave": "`",
    "Print": "Impr Pant",
    "mouse_up": "rueda ↑",
    "mouse_down": "rueda ↓",
    "mouse:272": "arrastrar",
    "mouse:273": "arrastrar (der.)",
    "SHIFT": "Shift",
    "CTRL": "Ctrl",
    "ALT": "Alt",
}


# The user's own actions and apps go first (they win over the ones above).
try:
    # lang-check: legacy-start
    _user_actions = [*CONFIG.get("action", []), *CONFIG.get("accion", [])]
    ACTIONS[:0] = [
        (a["regex"], a["name"] if "name" in a else a["nombre"], a.get("desc", ""), normalize_cat(a.get("cat", "")))
        for a in _user_actions
    ]
    APPS[:0] = [
        (a["regex"], a["name"] if "name" in a else a["nombre"], a.get("desc", ""))
        for a in CONFIG.get("app", [])
    ]
    # lang-check: legacy-end
    for p in [a[0] for a in ACTIONS] + [a[0] for a in APPS]:
        re.compile(p)
    OVERRIDES.update({k: (v[0], v[1]) for k, v in CONFIG.get("override", {}).items()})
    # lang-check: legacy-start
    SHORT_NAMES.update(CONFIG.get("cortos", {}))
    SHORT_NAMES.update(CONFIG.get("short_names", {}))
    ICONS.update(CONFIG.get("iconos", {}))
    ICONS.update(CONFIG.get("icons", {}))
    # lang-check: legacy-end
except (KeyError, IndexError, TypeError, re.error) as e:
    sys.exit(f"shortcuts.py: {config_path}: bad entry ({e!r})")


def format_keys(spec: str) -> str:
    parts = [p.strip() for p in spec.split("+") if p.strip()]
    return " + ".join(KEY_NAMES.get(p, p) for p in parts)


def clean_label(c: str) -> str:
    c = re.split(r"\s[(;:]|;|\(|\s—\s|, |: ", c.strip(), maxsplit=1)[0].strip()
    c = re.sub(r"\s+del shell$", "", c)
    if c.lower().startswith("dwindle"):
        c = "Partir al revés"
    return c[:1].upper() + c[1:] if c else ""


def description(c: str) -> str:
    c = re.sub(r"\s+", " ", c.strip()).rstrip(".")
    # lang-check: legacy-start
    _prefixes = CONFIG["strip_prefixes"] if "strip_prefixes" in CONFIG else CONFIG.get("quitar_prefijos", [])
    # lang-check: legacy-end
    for prefix in _prefixes:
        c = c.removeprefix(prefix)
    # A path in parentheses is a note for whoever edits the file.
    c = re.sub(r"\s*\([\w.-]+/[\w./-]+\)", "", c)
    # "Fijar (visible en todos…)": the part inside is the description.
    m = re.match(r"^\S+ \((.+)\)$", c)
    if m:
        c = m.group(1)
    return c[:1].upper() + c[1:] if c else ""


def category(code: str) -> str:
    if "ipc call" in code or "shell.service" in code:
        return "shell"
    # lang-check: legacy-start
    _cat_cmds = list(CONFIG.get("category_commands", {}).items()) + list(CONFIG.get("categorias_comandos", {}).items())
    # lang-check: legacy-end
    for cat, patron in _cat_cmds:
        if re.search(patron, code):
            return normalize_cat(cat)
    if re.search(r"hl\.dsp\.(window|focus|layout|submap|workspace)|ciclar\(|ws_scroll\(|kill -TERM", code):
        return "windows"
    return "utilities"


out = []
seen = set()
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except OSError as e:
    print(f"shortcuts.py: {e}", file=sys.stderr)
    lines = []


def add(keys: str, label: str, desc: str, cat: str) -> None:
    if not label or keys in seen:
        return
    seen.add(keys)
    out.append({
        "keys": keys, "label": label, "desc": desc, "cat": cat,
        "short": SHORT_NAMES.get(label, ""),
        "icon": ICONS.get(label, "keyboard"),
        "app": APP_ICONS.get(label, ""),
    })


# The top-level `if es_pc then` / `if not es_pc then` blocks, up to their `end`.
valid = True
for line in lines:
    b = re.match(r"^if (not )?es_pc then\b", line)
    if b:
        valid = IS_PC != bool(b.group(1))
        continue
    if re.match(r"^end\b", line):
        valid = True
        continue
    if not valid:
        continue
    m = re.match(r'^hl\.bind\((.*?)\s*,\s*(.*)$', line)
    if not m:
        continue
    spec = m.group(1).strip()
    rest = m.group(2)
    if "XF86" in spec or "release = true" in rest:
        continue
    # The comment is what follows the call's last `)`: a `--`
    # inside the command (systemctl --user) doesn't count.
    cm = re.search(r"\)\s*--\s*(.*)$", rest)
    comment = cm.group(1) if cm else ""
    code = rest[: cm.start() + 1] if cm else rest

    if spec.strip('"') in SPECIAL_KEYS:
        k, label, desc, cat = SPECIAL_KEYS[spec.strip('"')]
        add(k, label, desc, cat)
        continue
    if spec.strip('"') == "Super_R":
        continue

    # mod .. " + SHIFT + S"  /  "CTRL + " .. mod .. " + H"  /  "ALT + C"
    spec = spec.replace('" .. mod .. "', " Super ").replace('mod .. "', "Super ").replace('" .. mod', " Super").replace('"', "")
    if ".." in spec:
        continue
    spec = re.sub(r"\s+", " ", spec).strip()
    keys = format_keys(spec)

    label = desc = cat = ""
    app_desc = {}
    for p, n, d, c in ACTIONS:
        if re.search(p, code):
            label, desc, cat = n, d, c
            break
    if not label:
        a = re.search(r'app\((?:[^"]*")?([^" ]+)', code) or re.search(r'exec_cmd\("(?:uwsm app -- )?([^" ]+)', code)
        if a:
            program = a.group(1)
            # `es_pc and "uno" or "otro"`: the one that applies to this host.
            alt = re.search(r'es_pc and "([^" ]+)[^"]*" or "([^" ]+)', code)
            if alt:
                program = alt.group(1 if IS_PC else 2)
            for p, n, d in APPS:
                if re.search(p, program):
                    label, desc = n, d
                    app_desc[n] = d
                    if n == "Navegador":
                        APP_ICONS[n] = "google-chrome" if "chrome" in program else "firefox"
                    break
            if not label and not comment:
                label = f"Abrir {a.group(1).split('/')[-1]}"
    if not label:
        label = clean_label(comment)
    if comment:
        d = description(comment)
        # A comment that only repeats the name adds nothing.
        if d.lower() != label.lower():
            desc = d
    if keys in OVERRIDES:
        label, desc = OVERRIDES[keys]
    # The laptop's or the PC's, according to `es_pc`: the comment can be a
    # note in the file and not of the shortcut; the apps already bring their description.
    if label in ("Navegador", "Terminal", "Archivos", "Volumen y dispositivos"):
        desc = app_desc.get(label) or next(d for p, n, d in APPS if n == label)
    cat = cat or category(code)
    add(keys, label, desc, cat)

text = "\n".join(lines)
if re.search(r"for i = 1, 10 do", text):
    add("Super + 1…0", "Ir al workspace", "Del 1 al 10", "windows")
    add("Super + Shift + 1…0", "Mover la ventana al workspace", "Del 1 al 10", "windows")
    if re.search(r'mod \.\. " \+ ALT \+ " \.\. key', text):
        add("Super + Alt + 1…0", "Ir al workspace del monitor", "El N-ésimo del bloque del monitor enfocado", "windows")
        add("Super + Alt + Shift + 1…0", "Mover la ventana al workspace del monitor", "El N-ésimo del bloque del monitor enfocado", "windows")
if re.search(r'for _, dir in ipairs\(\{ "left"', text):
    add("Super + flechas", "Mover el foco", "Entre ventanas, en la dirección de la flecha", "windows")
    add("Super + Shift + flechas", "Mover la ventana", "En la dirección de la flecha", "windows")

# lang-check: legacy-start
_cat_names = {}
for _k, _v in CONFIG.get("categorias_nombres", {}).items():
    _cat_names[normalize_cat(_k)] = _v
for _k, _v in CONFIG.get("category_names", {}).items():
    _cat_names[normalize_cat(_k)] = _v
# lang-check: legacy-end
print(json.dumps({"categories": _cat_names, "shortcuts": out}, ensure_ascii=False))
