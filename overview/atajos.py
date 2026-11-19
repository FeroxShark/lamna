#!/usr/bin/env python3
"""Los atajos de teclado de Ferox, leídos de hyprland.lua, para la hoja de
atajos del shell (atajos/, `ipc call atajos toggle`).

Uso: atajos.py [hyprland.lua]  ->  una línea JSON [{keys, label, desc, cat}].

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
Antes (franja de atajos de la vista de workspaces) solo leía los de Super.
"""
import json
import os
import re
import socket
import sys

path = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.config/hypr/hyprland.lua")

# Lo propio de la PC (`if es_pc then ... end` en el archivo) solo cuenta en la
# PC; SHELL_HOST pisa el hostname, como en hyprland.lua.
ES_PC = (os.environ.get("SHELL_HOST") or socket.gethostname()) == "mi-pc"

# (regex sobre el código de la acción, nombre, descripción si la línea no trae
# comentario, categoría). La primera que coincide gana; sin categoría se deduce.
ACCIONES = [
    # El shell: `qs ... ipc call <objetivo> <función>`
    (r"ipc call launcher", "Buscar apps", "Abre el buscador de apps que sale de la pastilla", "shell"),
    (r"ipc call portapapeles", "Portapapeles", "Historial de lo que copiaste", "shell"),
    (r"ipc call bloqueo bloquear", "Bloquear la pantalla", "Pantalla de bloqueo del shell, sin suspender", "shell"),
    (r"ipc call captura texto", "Leer el texto de la pantalla", "Elegís un área y copia el texto que lee", "shell"),
    (r"ipc call captura", "Captura de pantalla", "Selector de área o ventana", "shell"),
    (r"ipc call configuracion", "Configuración", "Ajustes del shell", "shell"),
    (r"ipc call fondos", "Fondos de pantalla", "Selector de fondos", "shell"),
    (r"ipc call colorpicker", "Selector de color", "Copia el hex del píxel que elijas", "shell"),
    (r"ipc call grabacion region", "Grabar una región", "Elegís el área y graba", "shell"),
    (r"ipc call grabacion", "Grabar la pantalla", "Graba el monitor enfocado; otra vez para parar", "shell"),
    (r"ipc call power", "Menú de apagado", "Apagar o reiniciar; pregunta antes", "shell"),
    (r"ipc call notifs", "Notificaciones", "Panel de notificaciones", "shell"),
    (r"ipc call atajos", "Atajos de teclado", "Esta hoja", "shell"),
    (r"restart shell\.service", "Reiniciar el shell", "Por si se cayó o se colgó", "shell"),
    # Voz y Shark
    (r"widgets-reactivos/gpu", "Modelos en la GPU", "Panel para cargar y descargar modelos", "utilidades"),
    (r"shark-ctl ptt", "Hablarle a Shark", "Push-to-talk: al soltar manda el turno", "voz"),
    (r"shark-ctl paleta", "Paleta de Shark", "Comandos de Shark: silencio, modelo, tamaño, workers", "voz"),
    (r"handy", "Dictado", "Dictar con Handy", "voz"),
    (r"tts-selection", "Leer en voz alta", "Lee la selección", "voz"),
    (r"subtitulos", "Subtítulos en vivo", "De lo que suena; prende o apaga", "voz"),
    (r"shazam", "Reconocer la canción", "Escucha lo que suena y avisa cuál es", "voz"),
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
    (r"toggle_special", "Terminal flotante", "Muestra o esconde la terminal de los 60 %", "ventanas"),
]

# Apps: `app("comando ...")` o la primera palabra de un exec_cmd conocido.
APPS = [
    (r"kitty", "Terminal", "Abre kitty"),
    (r"google-chrome|firefox", "Navegador", "Abre Chrome" if ES_PC else "Abre Firefox"),
    (r"dolphin", "Archivos", "Dolphin con tema oscuro"),
    (r"pavucontrol", "Volumen y dispositivos", "Abre pavucontrol"),
]

# Lo que el comentario de la línea dice mal para una hoja de atajos.
OVERRIDES = {
    "Super + Shift + V": ("Salir del modo Viaje", "Apaga Viaje y prende los monitores. Salida de emergencia: no mover"),
    "Alt + C": ("Hablarle a Shark", "Mantenelo apretado para hablar; al soltar manda el turno"),
    "Alt + D": ("Descargar un enlace", "Baja la URL del portapapeles con yt-dlp o gallery-dl"),
    "Alt + Z": ("Grabar con gpu-screen-recorder", "Su overlay; si no corre, lo arranca abierto"),
}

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
    "Grabar con gpu-screen-recorder": "Grabar con overlay",
    "Volumen y dispositivos": "Volumen",
    "Ir al workspace del monitor": "Workspace del monitor",
    "Bloquear la pantalla": "Bloquear pantalla",
    "Reconocer la canción": "Reconocer canción",
}

# Símbolo (Material Symbols Rounded) por nombre de atajo.
ICONOS = {
    "Terminal": "terminal", "Navegador": "public", "Archivos": "folder",
    "Volumen y dispositivos": "volume_up", "Captura de pantalla": "screenshot_region",
    "Atajos de teclado": "keyboard", "Portapapeles": "content_paste",
    "Bloquear la pantalla": "lock", "Salir del modo Viaje": "flight_land",
    "Hablarle a Shark": "mic", "Paleta de Shark": "bolt",
    "Modelos en la GPU": "memory", "Fondos de pantalla": "wallpaper",
    "Selector de color": "colorize", "Grabar la pantalla": "videocam",
    "Grabar una región": "crop_free", "Reiniciar el shell": "restart_alt",
    "Dictado": "keyboard_voice", "Leer en voz alta": "record_voice_over",
    "Subtítulos en vivo": "closed_caption", "Reconocer la canción": "music_note",
    "Descargar un enlace": "download", "Grabar con gpu-screen-recorder": "screen_record",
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
    "Navegador": "google-chrome" if ES_PC else "firefox",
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
    c = re.sub(r"^Shark: ", "", c)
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
    if re.search(r"shark-ctl|handy|tts-selection|subtitulos|shazam", code):
        return "voz"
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
    for p, n, d, c in ACCIONES:
        if re.search(p, code):
            label, desc, cat = n, d, c
            break
    if not label:
        a = re.search(r'app\((?:[^"]*")?([^" ]+)', code) or re.search(r'exec_cmd\("(?:uwsm app -- )?([^" ]+)', code)
        if a:
            for p, n, d in APPS:
                if re.search(p, a.group(1)):
                    label, desc = n, d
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
        desc = next(d for p, n, d in APPS if n == label)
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

print(json.dumps(out, ensure_ascii=False))
