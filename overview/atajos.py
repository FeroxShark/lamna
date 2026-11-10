#!/usr/bin/env python3
"""Los atajos de Super de Ferox, con un nombre legible, para la franja de la
vista de workspaces (overview/Overview).

Uso: atajos.py [hyprland.lua]  ->  una línea JSON [{keys, label}].

Lee los `hl.bind(mod .. " + X", acción)` de primer nivel (no los de un
submap) y les pone nombre: el comentario de la línea si tiene, si no la
acción conocida (abrir una app, cerrar, pantalla completa…). Los que salen
de un `for` (workspaces, flechas) van resumidos en una línea cada uno. Lo
que no se puede nombrar no aparece. Corre en otro proceso, al arrancar y
cuando cambia el archivo.
"""
import json
import os
import re
import sys

path = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.config/hypr/hyprland.lua")

ACCIONES = [
    (r"window\.close\(", "Cerrar la ventana"),
    (r"window\.kill\(", "Forzar el cierre"),
    (r'fullscreen\(\{\s*mode\s*=\s*"fullscreen"', "Pantalla completa"),
    (r'fullscreen\(\{\s*mode\s*=\s*"maximized"', "Maximizar"),
    (r"window\.float\(", "Ventana flotante"),
    (r"window\.pin\(", "Fijar en todos los workspaces"),
    (r"window\.center\(", "Centrar la flotante"),
    (r'layout\("togglesplit"\)', "Partir al revés"),
    (r'submap\("resize"\)', "Cambiar el tamaño"),
    (r"ipc call launcher", "Buscar apps"),
    (r"ipc call portapapeles", "Portapapeles"),
    (r"ipc call bloqueo bloquear", "Bloquear"),
    (r"ipc call captura", "Captura de pantalla"),
    (r"ipc call configuracion", "Configuración"),
    (r"ipc call fondos", "Fondos"),
]
TECLAS = {"Return": "Enter", "Space": "Espacio", "mouse_up": "rueda ↑", "mouse_down": "rueda ↓", "SHIFT": "Shift", "CTRL": "Ctrl", "ALT": "Alt"}


def teclas(spec: str) -> str:
    parts = [p.strip() for p in spec.split("+")]
    return " + ".join(TECLAS.get(p, p) for p in parts)


def limpio(c: str) -> str:
    c = re.split(r"\s[(;:]|;|\(|\s—\s|, |: ", c.strip(), maxsplit=1)[0].strip()
    c = re.sub(r"\s+del shell$", "", c)
    if c.lower().startswith("dwindle"):
        c = "Partir al revés"
    return c[:1].upper() + c[1:] if c else ""


out = []
seen = set()
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except OSError as e:
    print(f"atajos.py: {e}", file=sys.stderr)
    lines = []
for line in lines:
    m = re.match(r'^hl\.bind\((.*?)\s*,\s*(.*)$', line)
    if not m:
        continue
    spec = m.group(1)
    if "mod" not in spec:
        continue
    # mod .. " + SHIFT + S"  /  "CTRL + " .. mod .. " + H"
    spec = spec.replace('" .. mod .. "', " Super ").replace('mod .. "', "Super ").replace('" .. mod', " Super").replace('"', "")
    if ".." in spec:
        continue
    spec = re.sub(r"\s+", " ", spec).strip()
    resto = m.group(2)
    # El comentario es lo que sigue al último `)` de la llamada: un `--`
    # adentro del comando (systemctl --user) no cuenta.
    cm = re.search(r"\)\s*--\s*(.*)$", resto)
    comentario = cm.group(1) if cm else ""
    # Las del shell tienen nombre fijo; si no, el comentario; si no, la acción.
    label = next((n for p, n in ACCIONES if "ipc call" in p and re.search(p, resto)), "") or limpio(comentario)
    if not label:
        a = re.search(r'app\("([^" ]+)', resto)
        if a:
            label = f"Abrir {a.group(1).split('/')[-1].replace('-stable', '').replace('-oscuro', '')}"
        else:
            label = next((n for p, n in ACCIONES if re.search(p, resto)), "")
    if not label:
        continue
    keys = teclas(spec)
    if keys in seen:
        continue
    seen.add(keys)
    out.append({"keys": keys, "label": label})

texto = "\n".join(lines)
if re.search(r"for i = 1, 10 do", texto):
    out.append({"keys": "Super + 1…0", "label": "Ir al workspace"})
    out.append({"keys": "Super + Shift + 1…0", "label": "Mover la ventana al workspace"})
if re.search(r'for _, dir in ipairs\(\{ "left"', texto):
    out.append({"keys": "Super + flechas", "label": "Mover el foco"})
    out.append({"keys": "Super + Shift + flechas", "label": "Mover la ventana"})
print(json.dumps(out, ensure_ascii=False))
