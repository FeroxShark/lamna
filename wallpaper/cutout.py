"""La máscara del personaje de un fondo, para el bloqueo (fondo/Recorte).

El reloj del bloqueo va detrás del personaje del fondo (Ferox 2026-11-15,
dirección A "Profundidad"): esto saca la máscara del personaje con rembg
(modelo isnet-anime, en la CPU, ~1 s por imagen) y mide cuánto del reloj
taparía. La máscara sale al tamaño con el que Qt carga el fondo (cubriendo
--tam, sin recortar), así el Image de la máscara usa el mismo sourceSize y
PreserveAspectCrop que el del fondo y calza píxel por píxel.

    recorte.py --tam 1920x1080 --reloj 0.137,0.37,-0.035 --cache DIR RUTA...

Por cada RUTA una línea JSON:
    {"path": RUTA, "mascara": PNG, "tapa": 0.31, "sujeto": 0.22, "luz": 0.04, "luzTodo": 0.2}
                                         (la máscara va en el alfa; luz: qué tan claro
                                         es el fondo detrás de los números)
    {"path": RUTA, "sin": "rembg"}       no está instalado (wallpaper/cutout-install.sh)
    {"path": RUTA, "error": "..."}

--reloj: dónde va el reloj, en fracciones del alto: el borde de arriba de
los números, el tamaño de la fuente y el espaciado (en em). `tapa` es la
parte de los números que queda debajo del personaje (0..1).

Lo ya hecho se lee del caché (DIR) sin cargar nada; lo que falta se hace con
el python del entorno de recorte-instalar.sh (se re-ejecuta con ese).
Nunca baja nada: sin el modelo, contesta "sin".
"""

import hashlib
import json
import os
import subprocess
import sys

_DATA_BASE = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "shell")
_NEW_DATA = os.path.join(_DATA_BASE, "cutout")
# lang-check: legacy-start
_OLD_DATA = os.path.join(_DATA_BASE, "recorte")
DATA = _NEW_DATA if os.path.isdir(_NEW_DATA) or not os.path.isdir(_OLD_DATA) else _OLD_DATA
# lang-check: legacy-end
VENV_PY = os.path.join(DATA, "venv", "bin", "python")
# rembg busca el modelo en U2NET_HOME/models/NOMBRE/NOMBRE.onnx.
MODELO = os.path.join(DATA, "models", "isnet-anime", "isnet-anime.onnx")
# Lo que se dibuja para medir la tapa: los números más llenos.
MUESTRA = "00:00"
# Un píxel con menos que esto en la máscara es fondo (el modelo deja un velo
# muy tenue en todo el cuadro, que oscurecería el reloj entero).
PISO = 16
VERSION = "3"


def args():
    a = sys.argv[1:]
    out = {"tam": None, "reloj": None, "cache": None, "paths": []}
    i = 0
    while i < len(a):
        if a[i] in ("--tam", "--reloj", "--cache") and i + 1 < len(a):
            out[a[i][2:]] = a[i + 1]
            i += 2
        else:
            out["paths"].append(a[i])
            i += 1
    w, h = (int(v) for v in out["tam"].split("x"))
    top, size, track = (float(v) for v in out["reloj"].split(","))
    return w, h, (top, size, track), out["reloj"], out["cache"], out["paths"]


def emit(d):
    print(json.dumps(d), flush=True)


def clave(path, w, h, reloj):
    st = os.stat(path)
    s = f"{path}|{st.st_mtime_ns}|{st.st_size}|{w}x{h}|{reloj}|{VERSION}"
    return hashlib.sha1(s.encode()).hexdigest()[:24]


def fuente():
    """El archivo y el índice de Inter Display Bold (la del reloj)."""
    try:
        out = subprocess.run(["fc-match", "-f", "%{file}\n%{index}", "Inter Display:bold"],
                             capture_output=True, text=True, timeout=5).stdout.split("\n")
        return out[0], int(out[1] or 0)
    except (OSError, ValueError, IndexError, subprocess.TimeoutExpired):
        return None, 0


def glifos(w, h, reloj):
    """Los números del reloj sobre un cuadro de w×h, como máscara."""
    from PIL import Image, ImageDraw, ImageFont
    top, size, track = reloj
    px = max(1, round(h * size))
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)
    path, index = fuente()
    try:
        font = ImageFont.truetype(path, px, index=index)
    except (OSError, TypeError, ValueError):
        font = None
    if font is None:
        # Sin la fuente, la caja de los números.
        cw = 2.6 * px
        d.rectangle([(w - cw) / 2, top * h, (w + cw) / 2, top * h + 0.727 * px], fill=255)
        return img
    tracking = track * px
    widths = [font.getlength(c) for c in MUESTRA]
    total = sum(widths) + tracking * (len(MUESTRA) - 1)
    ink_top = font.getbbox("0", anchor="ls")[1]
    baseline = top * h - ink_top
    x = (w - total) / 2
    for c, cw in zip(MUESTRA, widths):
        d.text((x, baseline), c, font=font, fill=255, anchor="ls")
        x += cw + tracking
    return img.point(lambda v: 255 if v > 127 else 0)


def claridad(img, glifos_, sujeto_):
    """Qué tan claro es el fondo detrás de los números (luminancia relativa
    media, 0..1): `luz` sin lo que tapa el personaje (el reloj detrás) y
    `luz_todo` con todo (el reloj adelante)."""
    import numpy as np
    a = np.asarray(img, dtype=np.float32) / 255
    a = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
    lum = a @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    g = np.asarray(glifos_) > 127
    s = np.asarray(sujeto_) > 127
    libre = g & ~s
    luz = float(lum[libre].mean()) if libre.any() else float(lum[g].mean())
    return round(luz, 3), round(float(lum[g].mean()), 3)


def hacer(paths, w, h, reloj, reloj_s, cache):
    os.environ.setdefault("OMP_NUM_THREADS", "2")
    os.environ["U2NET_HOME"] = DATA
    if not os.path.isfile(MODELO):
        for p in paths:
            emit({"path": p, "sin": "rembg"})
        return
    from PIL import Image, ImageChops
    from rembg import new_session, remove
    ses = new_session("isnet-anime", providers=["CPUExecutionProvider"])
    g = glifos(w, h, reloj)
    total = max(1, g.histogram()[255])
    for p in paths:
        try:
            k = clave(p, w, h, reloj_s)
            im = Image.open(p)
            im.draft("RGB", (w, h))
            im = im.convert("RGB")
            # El tamaño con el que Qt carga el fondo: cubre w×h sin recortar.
            s = max(w / im.width, h / im.height)
            sw, sh = max(w, round(im.width * s)), max(h, round(im.height * s))
            im = im.resize((sw, sh), Image.LANCZOS)
            m = remove(im, session=ses, only_mask=True)
            m = m.point(lambda v: 0 if v < PISO else v)
            # Lo que se ve: el centro de w×h, como PreserveAspectCrop.
            left, top = (sw - w) // 2, (sh - h) // 2
            vista = m.crop((left, top, left + w, top + h)).point(lambda v: 255 if v > 127 else 0)
            tapa = ImageChops.multiply(g, vista).histogram()[255] / total
            sujeto = vista.histogram()[255] / (w * h)
            luz, luz_todo = claridad(im.crop((left, top, left + w, top + h)), g, vista)
            png = os.path.join(cache, k + ".png")
            # La máscara va en el alfa (MultiEffect enmascara con el alfa).
            Image.merge("LA", (Image.new("L", m.size, 255), m)).save(png + ".tmp", "PNG", compress_level=6)
            os.replace(png + ".tmp", png)
            info = {"tapa": round(tapa, 3), "sujeto": round(sujeto, 3), "luz": luz, "luzTodo": luz_todo}
            with open(os.path.join(cache, k + ".json"), "w") as f:
                json.dump(info, f)
            emit({"path": p, "mascara": png, **info})
        except Exception as e:  # una imagen rota no corta las otras
            emit({"path": p, "error": f"{type(e).__name__}: {e}"})


def main():
    w, h, reloj, reloj_s, cache, paths = args()
    os.makedirs(cache, exist_ok=True)
    faltan = []
    for p in paths:
        try:
            k = clave(p, w, h, reloj_s)
        except OSError as e:
            emit({"path": p, "error": str(e)})
            continue
        png, js = os.path.join(cache, k + ".png"), os.path.join(cache, k + ".json")
        if os.path.isfile(png) and os.path.isfile(js):
            try:
                with open(js) as f:
                    emit({"path": p, "mascara": png, **json.load(f)})
                continue
            except (OSError, ValueError):
                pass
        faltan.append(p)
    if not faltan:
        return
    # El python del venv es un enlace al del sistema: se lo reconoce por sys.prefix.
    if os.path.realpath(sys.prefix) != os.path.realpath(os.path.join(DATA, "venv")):
        if not os.access(VENV_PY, os.X_OK):
            for p in faltan:
                emit({"path": p, "sin": "rembg"})
            return
        sys.stdout.flush()
        os.execv(VENV_PY, [VENV_PY, "-I", os.path.abspath(__file__), "--tam", f"{w}x{h}",
                           "--reloj", reloj_s, "--cache", cache, *faltan])
    hacer(faltan, w, h, reloj, reloj_s, cache)


if __name__ == "__main__":
    main()
