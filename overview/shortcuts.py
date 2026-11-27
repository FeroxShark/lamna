#!/usr/bin/env python3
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
    args    values of the label's {placeholders} (only "Open {program}")

The built-in texts (names, descriptions, short names, key names) come out in
English: shortcuts/Texts.qml lists them and the view translates them to the
interface language. What comes from hyprland.lua comments or from the user's
config is shown as written.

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


# The English name of a built-in shortcut is its id: what [short_names], [icons],
# [override] and [[app]] refer to. The names and keys from before the sheet was
# translated are still accepted, from the config and from hyprland.lua comments.
# lang-check: legacy-start
NAME_ALIASES = {
    "Buscar apps": "Search apps",
    "Portapapeles": "Clipboard",
    "Bloquear la pantalla": "Lock the screen",
    "Leer el texto de la pantalla": "Read text on screen",
    "Captura de pantalla": "Screenshot",
    "Configuración": "Settings",
    "Fondos de pantalla": "Wallpapers",
    "Selector de color": "Color picker",
    "Grabar una región": "Record a region",
    "Grabar la pantalla": "Record the screen",
    "Menú de apagado": "Power menu",
    "Notificaciones": "Notifications",
    "Atajos de teclado": "Keyboard shortcuts",
    "Reiniciar el shell": "Restart the shell",
    "Captura de una región a un archivo": "Capture a region to a file",
    "Cerrar la ventana": "Close the window",
    "Forzar el cierre": "Force close",
    "Finalizar tarea": "End task",
    "Pantalla completa": "Fullscreen",
    "Maximizar": "Maximize",
    "Ventana flotante": "Floating window",
    "Fijar en todos los workspaces": "Pin to all workspaces",
    "Centrar la flotante": "Center the floating window",
    "Mover la ventana": "Move the window",
    "Cambiar el tamaño": "Resize",
    "Partir al revés": "Flip the split",
    "Modo tamaño": "Resize mode",
    "Ventana siguiente": "Next window",
    "Ventana anterior": "Previous window",
    "Foco al monitor de la izquierda": "Focus the left monitor",
    "Foco al monitor de la derecha": "Focus the right monitor",
    "Mandar la ventana al monitor de la izquierda": "Send the window to the left monitor",
    "Mandar la ventana al monitor de la derecha": "Send the window to the right monitor",
    "Workspace siguiente": "Next workspace",
    "Workspace anterior": "Previous workspace",
    "Terminal flotante": "Floating terminal",
    "Navegador": "Browser",
    "Archivos": "Files",
    "Volumen y dispositivos": "Volume and devices",
    "Asomar la barra": "Peek the bar",
    "Ir al workspace": "Go to workspace",
    "Mover la ventana al workspace": "Move the window to a workspace",
    "Ir al workspace del monitor": "Go to the monitor's workspace",
    "Mover la ventana al workspace del monitor": "Move the window to the monitor's workspace",
    "Mover el foco": "Move focus",
}
KEY_ALIASES = {
    "Espacio": "Space",
    "Impr Pant": "Print Screen",
    "rueda ↑": "wheel ↑",
    "rueda ↓": "wheel ↓",
    "arrastrar": "drag",
    "arrastrar (der.)": "drag (right)",
    "flechas": "arrows",
    "Super (toque corto)": "Super (tap)",
    "Super (mantener)": "Super (hold)",
}
OPEN_PREFIXES = ("Open ", "Abrir ")
# lang-check: legacy-end


def canon(name: str) -> str:
    return NAME_ALIASES.get(name, name)


def canon_keys(keys: str) -> str:
    return " + ".join(KEY_ALIASES.get(p, p) for p in keys.split(" + "))


HOST = os.environ.get(_host_var) or socket.gethostname()
IS_PC = HOST in _pc_hosts

# (regex over the action's code, name, description if the line has no
# comment, category). The first match wins; without a category it's inferred.
ACTIONS = [
    # The shell: `qs ... ipc call <target> <function>`
    (r"ipc call launcher", "Search apps", "Opens the app search that comes out of the pill", "shell"),
    (r"ipc call (?:clipboard|portapapeles)", "Clipboard", "History of what you copied", "shell"),  # lang-check: no
    (r"ipc call (?:lock lock|bloqueo bloquear)", "Lock the screen", "The shell's lock screen, without suspending", "shell"),  # lang-check: no
    (r"ipc call (?:capture text|captura texto)", "Read text on screen", "Pick an area and it copies the text it reads", "shell"),  # lang-check: no
    (r"ipc call (?:capture|captura)", "Screenshot", "Area or window selector", "shell"),  # lang-check: no
    (r"ipc call (?:settings|configuracion)", "Settings", "Shell settings", "shell"),  # lang-check: no
    (r"ipc call (?:wallpapers|fondos)", "Wallpapers", "Wallpaper selector", "shell"),  # lang-check: no
    (r"ipc call colorpicker", "Color picker", "Copies the hex of the pixel you pick", "shell"),
    (r"ipc call (?:recording|grabacion) region", "Record a region", "Pick the area and it records", "shell"),  # lang-check: no
    (r"ipc call (?:recording|grabacion)", "Record the screen", "Records the focused monitor; again to stop", "shell"),  # lang-check: no
    (r"ipc call power", "Power menu", "Shut down or restart; asks first", "shell"),
    (r"ipc call notifs", "Notifications", "Notification panel", "shell"),
    (r"ipc call (?:shortcuts|atajos)", "Keyboard shortcuts", "This sheet", "shell"),  # lang-check: no
    (r"restart shell\.service", "Restart the shell", "In case it crashed or froze", "shell"),
    # Windows and workspaces
    (r"grim -g", "Capture a region to a file", "Saves to Pictures/Screenshots and copies the image", "utilities"),
    (r"window\.close\(", "Close the window", "", "windows"),
    (r"window\.kill\(", "Force close", "", "windows"),
    (r"kill -TERM", "End task", "For a frozen app: asks it to close and kills it after 2 s", "windows"),
    (r'fullscreen\(\{\s*mode\s*=\s*"fullscreen"', "Fullscreen", "", "windows"),
    (r'fullscreen\(\{\s*mode\s*=\s*"maximized"', "Maximize", "", "windows"),
    (r"window\.float\(", "Floating window", "Toggles the window between floating and tiled", "windows"),
    (r"window\.pin\(", "Pin to all workspaces", "", "windows"),
    (r"window\.center\(", "Center the floating window", "", "windows"),
    (r"window\.drag\(", "Move the window", "Hold the shortcut and drag", "windows"),
    (r"window\.resize\(\)", "Resize", "Hold the shortcut and drag", "windows"),
    (r'layout\("togglesplit"\)', "Flip the split", "Switches the split between horizontal and vertical", "windows"),
    (r'submap\("resize"\)', "Resize mode", "Arrows grow or shrink; Enter or Esc leave", "windows"),
    (r"ciclar\(true\)", "Next window", "Brings it to the front", "windows"),
    (r"ciclar\(false\)", "Previous window", "Brings it to the front", "windows"),
    (r'focus\(\{\s*monitor\s*=\s*"l"', "Focus the left monitor", "", "windows"),
    (r'focus\(\{\s*monitor\s*=\s*"r"', "Focus the right monitor", "", "windows"),
    (r'move\(\{\s*monitor\s*=\s*"l"', "Send the window to the left monitor", "", "windows"),
    (r'move\(\{\s*monitor\s*=\s*"r"', "Send the window to the right monitor", "", "windows"),
    (r"ws_scroll\(-1\)", "Next workspace", "Stays within the monitor's block", "windows"),
    (r"ws_scroll\(1\)", "Previous workspace", "Stays within the monitor's block", "windows"),
    (r"toggle_special", "Floating terminal", "Shows or hides the floating terminal", "windows"),
]

# Apps: `app("command ...")` or the first word of a known exec_cmd.
APPS = [
    (r"kitty", "Terminal", "Opens kitty"),
    (r"google-chrome", "Browser", "Opens Chrome"),
    (r"firefox", "Browser", "Opens Firefox"),
    (r"dolphin", "Files", "Opens Dolphin"),
    (r"pavucontrol", "Volume and devices", "Opens pavucontrol"),
]

# What the line's comment gets wrong for a shortcut sheet
# (`[override]` in the config): keys -> (name, description).
OVERRIDES = {}

# Short name for the card when the label is long (the whole label
# is still what gets searched and what the tooltip shows).
SHORT_NAMES = {
    "Capture a region to a file": "Region to file",
    "Focus the left monitor": "Focus monitor ←",
    "Focus the right monitor": "Focus monitor →",
    "Send the window to the left monitor": "Window to monitor ←",
    "Send the window to the right monitor": "Window to monitor →",
    "Move the window to the monitor's workspace": "Window to monitor ws.",
    "Move the window to a workspace": "Window to workspace",
    "Pin to all workspaces": "Pin to all",
    "Read text on screen": "Read text",
    "Volume and devices": "Volume",
    "Go to the monitor's workspace": "Monitor workspace",
    "Lock the screen": "Lock screen",
}

# Symbol (Material Symbols Rounded) by shortcut name.
ICONS = {
    "Terminal": "terminal", "Browser": "public", "Files": "folder",
    "Volume and devices": "volume_up", "Screenshot": "screenshot_region",
    "Keyboard shortcuts": "keyboard", "Clipboard": "content_paste",
    "Lock the screen": "lock", "Wallpapers": "wallpaper",
    "Color picker": "colorize", "Record the screen": "videocam",
    "Record a region": "crop_free", "Restart the shell": "restart_alt",
    "Close the window": "close", "Force close": "cancel", "End task": "block",
    "Fullscreen": "fullscreen", "Maximize": "crop_square",
    "Floating window": "picture_in_picture", "Pin to all workspaces": "push_pin",
    "Center the floating window": "center_focus_strong", "Flip the split": "vertical_split",
    "Next window": "flip_to_front", "Previous window": "flip_to_back",
    "Resize mode": "tune", "Resize": "aspect_ratio", "Move the window": "drag_pan",
    "Focus the left monitor": "west", "Focus the right monitor": "east",
    "Send the window to the left monitor": "arrow_left_alt",
    "Send the window to the right monitor": "arrow_right_alt",
    "Next workspace": "navigate_next", "Previous workspace": "navigate_before",
    "Floating terminal": "call_to_action", "Power menu": "power_settings_new",
    "Notifications": "notifications", "Settings": "settings",
    "Search apps": "search", "Peek the bar": "visibility",
    "Capture a region to a file": "photo_camera",
    "Read text on screen": "document_scanner",
    "Go to workspace": "dashboard", "Move the window to a workspace": "input",
    "Go to the monitor's workspace": "dashboard",
    "Move the window to the monitor's workspace": "input",
    "Move focus": "open_with",
}
APP_ICONS = {
    "Terminal": "kitty", "Files": "org.kde.dolphin", "Volume and devices": "pavucontrol",
    "Browser": "firefox",
}

# Special keys that come out without `mod`.
SPECIAL_KEYS = {
    "F19": ("Super (tap)", "Search apps", "Opens the app search that comes out of the pill", "shell"),
    "Super_L": ("Super (hold)", "Peek the bar", "Holding Super shows the pill; after 0.5 s, the workspace overview", "shell"),
}

KEY_NAMES = {
    "Return": "Enter",
    "Space": "Space",
    "grave": "`",
    "Print": "Print Screen",
    "mouse_up": "wheel ↑",
    "mouse_down": "wheel ↓",
    "mouse:272": "drag",
    "mouse:273": "drag (right)",
    "SHIFT": "Shift",
    "CTRL": "Ctrl",
    "ALT": "Alt",
}


# The user's own actions and apps go first (they win over the ones above).
try:
    # lang-check: legacy-start
    _user_actions = [*CONFIG.get("action", []), *CONFIG.get("accion", [])]
    ACTIONS[:0] = [
        (a["regex"], canon(a["name"] if "name" in a else a["nombre"]), a.get("desc", ""), normalize_cat(a.get("cat", "")))
        for a in _user_actions
    ]
    APPS[:0] = [
        (a["regex"], canon(a["name"] if "name" in a else a["nombre"]), a.get("desc", ""))
        for a in CONFIG.get("app", [])
    ]
    # lang-check: legacy-end
    for p in [a[0] for a in ACTIONS] + [a[0] for a in APPS]:
        re.compile(p)
    OVERRIDES.update({canon_keys(k): (canon(v[0]), v[1]) for k, v in CONFIG.get("override", {}).items()})
    # lang-check: legacy-start
    for table in ("cortos", "short_names"):
        SHORT_NAMES.update({canon(k): v for k, v in CONFIG.get(table, {}).items()})
    for table in ("iconos", "icons"):
        ICONS.update({canon(k): v for k, v in CONFIG.get(table, {}).items()})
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
        c = "Flip the split"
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


def add(keys: str, label: str, desc: str, cat: str, program: str = "") -> None:
    """`program` fills the label's {program}; the view translates the template."""
    if not label or keys in seen:
        return
    seen.add(keys)
    # An unnamed program is customized by its whole name ("Open foo").
    ids = [p + program for p in OPEN_PREFIXES] if program else [label]
    entry = {
        "keys": keys, "label": label, "desc": desc, "cat": cat,
        "short": next((SHORT_NAMES[i] for i in ids if i in SHORT_NAMES), ""),
        "icon": next((ICONS[i] for i in ids if i in ICONS), "keyboard"),
        "app": APP_ICONS.get(label, ""),
    }
    if program:
        entry["args"] = {"program": program}
    out.append(entry)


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

    label = desc = cat = program_name = ""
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
                    if n == "Browser":
                        APP_ICONS[n] = "google-chrome" if "chrome" in program else "firefox"
                    break
            if not label and not comment:
                label = "Open {program}"
                program_name = a.group(1).split("/")[-1]
    if not label:
        label = canon(clean_label(comment))
    if comment:
        d = description(comment)
        # A comment that only repeats the name adds nothing.
        if canon(d).lower() != label.replace("{program}", program_name).lower():
            desc = d
    if keys in OVERRIDES:
        label, desc = OVERRIDES[keys]
        program_name = ""
    # The laptop's or the PC's, according to `es_pc`: the comment can be a
    # note in the file and not of the shortcut; the apps already bring their description.
    if label in ("Browser", "Terminal", "Files", "Volume and devices"):
        desc = app_desc.get(label) or next(d for p, n, d in APPS if n == label)
    cat = cat or category(code)
    add(keys, label, desc, cat, program_name)

text = "\n".join(lines)
if re.search(r"for i = 1, 10 do", text):
    add("Super + 1…0", "Go to workspace", "From 1 to 10", "windows")
    add("Super + Shift + 1…0", "Move the window to a workspace", "From 1 to 10", "windows")
    if re.search(r'mod \.\. " \+ ALT \+ " \.\. key', text):
        add("Super + Alt + 1…0", "Go to the monitor's workspace", "The Nth one in the focused monitor's block", "windows")
        add("Super + Alt + Shift + 1…0", "Move the window to the monitor's workspace", "The Nth one in the focused monitor's block", "windows")
if re.search(r'for _, dir in ipairs\(\{ "left"', text):
    add("Super + arrows", "Move focus", "Between windows, in the arrow's direction", "windows")
    add("Super + Shift + arrows", "Move the window", "In the arrow's direction", "windows")

# lang-check: legacy-start
_cat_names = {}
for _k, _v in CONFIG.get("categorias_nombres", {}).items():
    _cat_names[normalize_cat(_k)] = _v
for _k, _v in CONFIG.get("category_names", {}).items():
    _cat_names[normalize_cat(_k)] = _v
# lang-check: legacy-end
print(json.dumps({"categories": _cat_names, "shortcuts": out}, ensure_ascii=False))
