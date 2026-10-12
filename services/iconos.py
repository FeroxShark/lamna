#!/usr/bin/env python3
"""Busca en disco los íconos que Qt no encontró (services/Applications.qml).

    iconos.py <nombre> [<nombre> ...]

Para cada nombre de ícono (el `Icon=` de un .desktop, sin ruta) busca su
archivo en el tema de íconos, en los temas de los que hereda, en hicolor y
en pixmaps. Una línea de JSON por stdout: `{"nombre": "/ruta/al/archivo"}`,
solo con los que encontró.

Por qué existe: el shell vive días y Qt no vuelve a mirar el disco. Con un
`icon-theme.cache` en la carpeta del tema (Steam lo genera en
~/.local/share/icons/hicolor) Qt confía en el caché que leyó al arrancar, y
además se guarda cada "no existe": un ícono instalado después de que arrancó
el shell no aparece hasta reiniciarlo. Este script mira el disco de verdad,
en otro proceso (recorrer un tema son decenas de milisegundos).

El tema es el de QS_ICON_THEME (run.sh) o, si no viene, el de GTK.
"""
import json
import os
import re
import sys

EXTS = (".svg", ".png")
HOME = os.path.expanduser("~")
DATA_HOME = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share")
DATA_DIRS = [DATA_HOME] + [
    d for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if d
]
BASES = [os.path.join(HOME, ".icons")] + [os.path.join(d, "icons") for d in DATA_DIRS]


def tema_gtk() -> str:
    config = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
    try:
        with open(os.path.join(config, "gtk-3.0/settings.ini"), encoding="utf-8", errors="replace") as f:
            for line in f:
                k, _, v = line.strip().partition("=")
                if k.strip() == "gtk-icon-theme-name" and v.strip():
                    return v.strip()
    except OSError:
        pass
    return ""


def hereda(tema: str) -> list[str]:
    """Los temas de `Inherits=` del index.theme de `tema`."""
    for base in BASES:
        try:
            with open(os.path.join(base, tema, "index.theme"), encoding="utf-8", errors="replace") as f:
                for line in f:
                    k, _, v = line.strip().partition("=")
                    if k.strip() == "Inherits":
                        return [t.strip() for t in v.split(",") if t.strip()]
        except OSError:
            continue
        return []
    return []


def temas() -> list[str]:
    """El tema, lo que hereda (en orden) y hicolor al final."""
    orden: list[str] = []
    cola = [os.environ.get("QS_ICON_THEME") or tema_gtk() or "hicolor"]
    while cola:
        t = cola.pop(0)
        if t and t not in orden:
            orden.append(t)
            cola += hereda(t)
    if "hicolor" in orden:
        orden.remove("hicolor")
    return orden + ["hicolor"]


def buscar(nombres: set[str]) -> dict[str, str]:
    """Nombre -> archivo: gana el tema que está antes; adentro de un tema,
    el svg o el png más grande."""
    hallados: dict[str, tuple[int, str]] = {}
    orden = temas()
    for puesto, tema in enumerate(orden):
        for base in BASES:
            raiz = os.path.join(base, tema)
            for carpeta, _, archivos in os.walk(raiz):
                for archivo in archivos:
                    nombre, ext = os.path.splitext(archivo)
                    if nombre not in nombres or ext not in EXTS:
                        continue
                    m = re.search(r"/(\d+)(?:x\d+)?(?:@\d+x?)?(?:/|$)", carpeta[len(raiz):] + "/")
                    lado = 512 if ext == ".svg" else int(m.group(1)) if m else 32
                    puntos = (len(orden) - puesto) * 10000 + min(lado, 512)
                    if nombre not in hallados or hallados[nombre][0] < puntos:
                        hallados[nombre] = (puntos, os.path.join(carpeta, archivo))
    salida = {k: v[1] for k, v in hallados.items()}
    for nombre in nombres - set(salida):
        for d in DATA_DIRS:
            for ext in EXTS:
                ruta = os.path.join(d, "pixmaps", nombre + ext)
                if nombre not in salida and os.path.isfile(ruta):
                    salida[nombre] = ruta
    return salida


if __name__ == "__main__":
    print(json.dumps(buscar({n for n in sys.argv[1:] if n and "/" not in n})))
