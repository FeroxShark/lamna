#!/usr/bin/env python3
"""Los atajos de teclado, leídos de hyprland.lua, para la hoja de
atajos del shell (atajos/, `ipc call atajos toggle`).

Uso: atajos.py [hyprland.lua]  ->  una línea JSON
{"categorias": {id: nombre}, "atajos": [{keys, label, desc, cat}]}.

Lee los `hl.bind(...)` de primer nivel (no los de un submap ni los de las
teclas multimedia XF86), cada uno con:

    keys    las teclas legibles ("Super + Shift + S")
    label   el nombre corto: el de la acción que se conoce (las del shell, las
            apps, cerrar, pantalla completa…) o, si no, el comentario de la
            línea recortado
    desc    el comentario de la línea entero (si no tiene, el de la acción)
    cat     shell | ventanas | voz | utilidades
    corto   el nombre para la tarjeta de la hoja, si el label es largo
    icon    símbolo (Material Symbols) que representa la acción
    app     nombre de ícono de la app (tema freedesktop), si es una app

Los que salen de un `for` (workspaces, flechas, Super+Alt+N) van resumidos en
una línea cada uno. Lo que no se puede nombrar no aparece. Corre en otro
proceso, al arrancar y cuando cambia el archivo (el shell vigila hyprland.lua).

Lo propio de cada uno (qué host es "la PC", nombres para sus scripts, textos
e íconos) va fuera del repo, en ~/.config/shell/atajos.toml
(SHELL_ATAJOS_CONFIG lo cambia). Ejemplo: ejemplos/atajos.toml.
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
    print(f"atajos.py: {config_path}: {e}", file=sys.stderr)

# Los bloques `if es_pc then ... end` del archivo solo cuentan en los hosts de
# `hosts_pc`; `variable_host` nombra la variable que pisa el hostname, si el
# hyprland.lua usa una.
# lang-check: legacy-start
_host_var = CONFIG.get("host_var") or CONFIG.get("variable_host") or ""
_pc_hosts = CONFIG["pc_hosts"] if "pc_hosts" in CONFIG else CONFIG.get("hosts_pc", [])
CAT_ALIASES = {
    "windows": "ventanas",
    "voice": "voz",
    "utilities": "utilidades",
}
# lang-check: legacy-end


def normalize_cat(cat: str) -> str:
    return CAT_ALIASES.get(cat, cat) if cat else ""


HOST = os.environ.get(_host_var) or socket.gethostname()
ES_PC = HOST in _pc_hosts

# (regex sobre el código de la acción, nombre, descripción si la línea no trae
# comentario, categoría). La primera que coincide gana; sin categoría se deduce.
ACCIONES = [
    # El shell: `qs ... ipc call <objetivo> <función>`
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
    # Ventanas y workspaces
    (r"grim -g", "Captura de una región a un archivo", "Guarda en Imágenes/Screenshots y copia la imagen", "utilidades"),
    (r"window\.close\(", "Cerrar la ventana", "", "ventanas"),
    (r"window\.kill\(", "Forzar el cierre", "", "ventanas"),
    (r"kill -TERM", "Finalizar tarea", "Para la app colgada: pide cerrar y, a los 2 s, la mata", "ventanas"),
    (r'fullscreen\(\{\s*mode\s*=\s*"fullscreen"', "Pantalla completa", "", "ventanas"),
    (r'fullscreen\(\{\s*mode\s*=\s*"maximized"', "Maximizar", "", "ventanas"),
    (r"window\.float\(", "Ventana flotante", "Pasa la ventana a flotante y de vuelta", "ventanas"),
    (r"window\.pin\(", "Fijar en todos los workspaces", "", "ventanas"),
    (r"window\.center\(", "Centrar la flotante", "", "ventanas"),
    (r"window\.drag\(", "Mover la ventana", "Mantené el atajo y arrastrá", "ventanas"),
    (r"window\.resize\(\)", "Cambiar el tamaño", "Mantené el atajo y arrastrá", "ventanas"),
    (r'layout\("togglesplit"\)', "Partir al revés", "Cambia el corte entre horizontal y vertical", "ventanas"),
    (r'submap\("resize"\)', "Modo tamaño", "Flechas para agrandar o achicar; Enter o Esc salen", "ventanas"),
    (r"ciclar\(true\)", "Ventana siguiente", "La trae al frente", "ventanas"),
    (r"ciclar\(false\)", "Ventana anterior", "La trae al frente", "ventanas"),
    (r'focus\(\{\s*monitor\s*=\s*"l"', "Foco al monitor de la izquierda", "", "ventanas"),
    (r'focus\(\{\s*monitor\s*=\s*"r"', "Foco al monitor de la derecha", "", "ventanas"),
    (r'move\(\{\s*monitor\s*=\s*"l"', "Mandar la ventana al monitor de la izquierda", "", "ventanas"),
    (r'move\(\{\s*monitor\s*=\s*"r"', "Mandar la ventana al monitor de la derecha", "", "ventanas"),
    (r"ws_scroll\(-1\)", "Workspace siguiente", "Sin salir del bloque del monitor", "ventanas"),
    (r"ws_scroll\(1\)", "Workspace anterior", "Sin salir del bloque del monitor", "ventanas"),
    (r"toggle_special", "Terminal flotante", "Muestra o esconde la terminal flotante", "ventanas"),
]

# Apps: `app("comando ...")` o la primera palabra de un exec_cmd conocido.
APPS = [
    (r"kitty", "Terminal", "Abre kitty"),
    (r"google-chrome", "Navegador", "Abre Chrome"),
    (r"firefox", "Navegador", "Abre Firefox"),
    (r"dolphin", "Archivos", "Abre Dolphin"),
    (r"pavucontrol", "Volumen y dispositivos", "Abre pavucontrol"),
]

# Lo que el comentario de la línea dice mal para una hoja de atajos
# (`[override]` de la config): teclas -> (nombre, descripción).
OVERRIDES = {}

# Nombre corto para la tarjeta cuando el label es largo (el label entero
# sigue siendo lo que se busca y lo que dice el tooltip).
CORTOS = {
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

# Símbolo (Material Symbols Rounded) por nombre de atajo.
ICONOS = {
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
ICONO_APP = {
    "Terminal": "kitty", "Archivos": "org.kde.dolphin", "Volumen y dispositivos": "pavucontrol",
    "Navegador": "firefox",
}

# Teclas especiales que salen sin `mod`.
ESPECIALES = {
    "F19": ("Super (toque corto)", "Buscar apps", "Abre el buscador de apps que sale de la pastilla", "shell"),
    "Super_L": ("Super (mantener)", "Asomar la barra", "Con Super apretada la pastilla se muestra; a los 0,5 s, la vista de workspaces", "shell"),
}

TECLAS = {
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


# Lo del usuario: sus acciones y apps van primero (ganan a las de arriba).
try:
    # lang-check: legacy-start
    _user_actions = [*CONFIG.get("action", []), *CONFIG.get("accion", [])]
    ACCIONES[:0] = [
        (a["regex"], a["name"] if "name" in a else a["nombre"], a.get("desc", ""), normalize_cat(a.get("cat", "")))
        for a in _user_actions
    ]
    APPS[:0] = [
        (a["regex"], a["name"] if "name" in a else a["nombre"], a.get("desc", ""))
        for a in CONFIG.get("app", [])
    ]
    # lang-check: legacy-end
    for p in [a[0] for a in ACCIONES] + [a[0] for a in APPS]:
        re.compile(p)
    OVERRIDES.update({k: (v[0], v[1]) for k, v in CONFIG.get("override", {}).items()})
    # lang-check: legacy-start
    CORTOS.update(CONFIG.get("cortos", {}))
    CORTOS.update(CONFIG.get("short_names", {}))
    ICONOS.update(CONFIG.get("iconos", {}))
    ICONOS.update(CONFIG.get("icons", {}))
    # lang-check: legacy-end
except (KeyError, IndexError, TypeError, re.error) as e:
    sys.exit(f"atajos.py: {config_path}: entrada mal escrita ({e!r})")


def teclas(spec: str) -> str:
    parts = [p.strip() for p in spec.split("+") if p.strip()]
    return " + ".join(TECLAS.get(p, p) for p in parts)


def limpio(c: str) -> str:
    c = re.split(r"\s[(;:]|;|\(|\s—\s|, |: ", c.strip(), maxsplit=1)[0].strip()
    c = re.sub(r"\s+del shell$", "", c)
    if c.lower().startswith("dwindle"):
        c = "Partir al revés"
    return c[:1].upper() + c[1:] if c else ""


def descripcion(c: str) -> str:
    c = re.sub(r"\s+", " ", c.strip()).rstrip(".")
    # lang-check: legacy-start
    _prefixes = CONFIG["strip_prefixes"] if "strip_prefixes" in CONFIG else CONFIG.get("quitar_prefijos", [])
    # lang-check: legacy-end
    for prefijo in _prefixes:
        c = c.removeprefix(prefijo)
    # Una ruta entre paréntesis es una nota para quien edita el archivo.
    c = re.sub(r"\s*\([\w.-]+/[\w./-]+\)", "", c)
    # "Fijar (visible en todos…)": lo de adentro es la descripción.
    m = re.match(r"^\S+ \((.+)\)$", c)
    if m:
        c = m.group(1)
    return c[:1].upper() + c[1:] if c else ""


def categoria(code: str) -> str:
    if "ipc call" in code or "shell.service" in code:
        return "shell"
    # lang-check: legacy-start
    _cat_cmds = list(CONFIG.get("category_commands", {}).items()) + list(CONFIG.get("categorias_comandos", {}).items())
    # lang-check: legacy-end
    for cat, patron in _cat_cmds:
        if re.search(patron, code):
            return normalize_cat(cat)
    if re.search(r"hl\.dsp\.(window|focus|layout|submap|workspace)|ciclar\(|ws_scroll\(|kill -TERM", code):
        return "ventanas"
    return "utilidades"


out = []
seen = set()
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except OSError as e:
    print(f"atajos.py: {e}", file=sys.stderr)
    lines = []


def agregar(keys: str, label: str, desc: str, cat: str) -> None:
    if not label or keys in seen:
        return
    seen.add(keys)
    out.append({
        "keys": keys, "label": label, "desc": desc, "cat": cat,
        "corto": CORTOS.get(label, ""),
        "icon": ICONOS.get(label, "keyboard"),
        "app": ICONO_APP.get(label, ""),
    })


# Bloques `if es_pc then` / `if not es_pc then` de primer nivel, hasta su `end`.
vale = True
for line in lines:
    b = re.match(r"^if (not )?es_pc then\b", line)
    if b:
        vale = ES_PC != bool(b.group(1))
        continue
    if re.match(r"^end\b", line):
        vale = True
        continue
    if not vale:
        continue
    m = re.match(r'^hl\.bind\((.*?)\s*,\s*(.*)$', line)
    if not m:
        continue
    spec = m.group(1).strip()
    resto = m.group(2)
    if "XF86" in spec or "release = true" in resto:
        continue
    # El comentario es lo que sigue al último `)` de la llamada: un `--`
    # adentro del comando (systemctl --user) no cuenta.
    cm = re.search(r"\)\s*--\s*(.*)$", resto)
    comentario = cm.group(1) if cm else ""
    code = resto[: cm.start() + 1] if cm else resto

    if spec.strip('"') in ESPECIALES:
        k, label, desc, cat = ESPECIALES[spec.strip('"')]
        agregar(k, label, desc, cat)
        continue
    if spec.strip('"') == "Super_R":
        continue

    # mod .. " + SHIFT + S"  /  "CTRL + " .. mod .. " + H"  /  "ALT + C"
    spec = spec.replace('" .. mod .. "', " Super ").replace('mod .. "', "Super ").replace('" .. mod', " Super").replace('"', "")
    if ".." in spec:
        continue
    spec = re.sub(r"\s+", " ", spec).strip()
    keys = teclas(spec)

    label = desc = cat = ""
    app_desc = {}
    for p, n, d, c in ACCIONES:
        if re.search(p, code):
            label, desc, cat = n, d, c
            break
    if not label:
        a = re.search(r'app\((?:[^"]*")?([^" ]+)', code) or re.search(r'exec_cmd\("(?:uwsm app -- )?([^" ]+)', code)
        if a:
            programa = a.group(1)
            # `es_pc and "uno" or "otro"`: el que le toca a este host.
            alt = re.search(r'es_pc and "([^" ]+)[^"]*" or "([^" ]+)', code)
            if alt:
                programa = alt.group(1 if ES_PC else 2)
            for p, n, d in APPS:
                if re.search(p, programa):
                    label, desc = n, d
                    app_desc[n] = d
                    if n == "Navegador":
                        ICONO_APP[n] = "google-chrome" if "chrome" in programa else "firefox"
                    break
            if not label and not comentario:
                label = f"Abrir {a.group(1).split('/')[-1]}"
    if not label:
        label = limpio(comentario)
    if comentario:
        d = descripcion(comentario)
        # Un comentario que solo repite el nombre no aporta.
        if d.lower() != label.lower():
            desc = d
    if keys in OVERRIDES:
        label, desc = OVERRIDES[keys]
    # Los de la laptop o la PC según `es_pc`: el comentario puede ser una
    # nota del archivo y no del atajo; las apps ya traen su descripción.
    if label in ("Navegador", "Terminal", "Archivos", "Volumen y dispositivos"):
        desc = app_desc.get(label) or next(d for p, n, d in APPS if n == label)
    cat = cat or categoria(code)
    agregar(keys, label, desc, cat)

texto = "\n".join(lines)
if re.search(r"for i = 1, 10 do", texto):
    agregar("Super + 1…0", "Ir al workspace", "Del 1 al 10", "ventanas")
    agregar("Super + Shift + 1…0", "Mover la ventana al workspace", "Del 1 al 10", "ventanas")
    if re.search(r'mod \.\. " \+ ALT \+ " \.\. key', texto):
        agregar("Super + Alt + 1…0", "Ir al workspace del monitor", "El N-ésimo del bloque del monitor enfocado", "ventanas")
        agregar("Super + Alt + Shift + 1…0", "Mover la ventana al workspace del monitor", "El N-ésimo del bloque del monitor enfocado", "ventanas")
if re.search(r'for _, dir in ipairs\(\{ "left"', texto):
    agregar("Super + flechas", "Mover el foco", "Entre ventanas, en la dirección de la flecha", "ventanas")
    agregar("Super + Shift + flechas", "Mover la ventana", "En la dirección de la flecha", "ventanas")

# lang-check: legacy-start
_cat_names = {}
for _k, _v in CONFIG.get("categorias_nombres", {}).items():
    _cat_names[normalize_cat(_k)] = _v
for _k, _v in CONFIG.get("category_names", {}).items():
    _cat_names[normalize_cat(_k)] = _v
# lang-check: legacy-end
print(json.dumps({"categorias": _cat_names, "atajos": out}, ensure_ascii=False))
