"""The mask of a wallpaper's character, for the lock screen (wallpaper/Cutout).

The lock clock goes behind the wallpaper's character (Ferox 2026-11-15,
direction A "Depth"): this extracts the character mask with rembg (model
isnet-anime, on the CPU, ~1 s per image) and measures how much of the clock it
would cover. The mask comes out at the size Qt loads the wallpaper (covering
--size, uncropped), so the mask's Image uses the same sourceSize and
PreserveAspectCrop as the wallpaper's and lines up pixel by pixel.

    cutout.py --size 1920x1080 --clock 0.137,0.37,-0.035 --cache DIR PATH...

One JSON line per PATH:
    {"path": PATH, "mask": PNG, "cover": 0.31, "subject": 0.22, "light": 0.04, "lightAll": 0.2}
                                         (the mask is in the alpha; light: how bright
                                         the wallpaper is behind the digits)
    {"path": PATH, "missing": "rembg"}   not installed (wallpaper/cutout-install.sh)
    {"path": PATH, "error": "..."}

--clock: where the clock goes, as fractions of the height: the top edge of the
digits, the font size and the letter spacing (in em). `cover` is the part of
the digits that ends up under the character (0..1).

What is already done is read from the cache (DIR) without loading anything;
what is missing is done with the python of the cutout-install.sh environment
(it re-executes with it). Never downloads anything: without the model, it
answers "missing".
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
# rembg looks for the model in U2NET_HOME/models/NAME/NAME.onnx.
MODEL = os.path.join(DATA, "models", "isnet-anime", "isnet-anime.onnx")
# What is drawn to measure the cover: the fullest digits.
SAMPLE = "00:00"
# A pixel below this in the mask is background (the model leaves a very faint
# veil over the whole frame, which would darken the whole clock).
FLOOR = 16
VERSION = "3"


def args():
    a = sys.argv[1:]
    out = {"size": None, "clock": None, "cache": None, "paths": []}
    i = 0
    while i < len(a):
        if a[i] in ("--size", "--clock", "--cache") and i + 1 < len(a):
            out[a[i][2:]] = a[i + 1]
            i += 2
        else:
            out["paths"].append(a[i])
            i += 1
    w, h = (int(v) for v in out["size"].split("x"))
    top, size, track = (float(v) for v in out["clock"].split(","))
    return w, h, (top, size, track), out["clock"], out["cache"], out["paths"]


def emit(d):
    print(json.dumps(d), flush=True)


def cache_key(path, w, h, clock):
    st = os.stat(path)
    s = f"{path}|{st.st_mtime_ns}|{st.st_size}|{w}x{h}|{clock}|{VERSION}"
    return hashlib.sha1(s.encode()).hexdigest()[:24]


def font_file():
    """File and index of Inter Display Bold (the clock font)."""
    try:
        out = subprocess.run(["fc-match", "-f", "%{file}\n%{index}", "Inter Display:bold"],
                             capture_output=True, text=True, timeout=5).stdout.split("\n")
        return out[0], int(out[1] or 0)
    except (OSError, ValueError, IndexError, subprocess.TimeoutExpired):
        return None, 0


def glyphs(w, h, clock):
    """The clock digits over a w×h frame, as a mask."""
    from PIL import Image, ImageDraw, ImageFont
    top, size, track = clock
    px = max(1, round(h * size))
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)
    path, index = font_file()
    try:
        font = ImageFont.truetype(path, px, index=index)
    except (OSError, TypeError, ValueError):
        font = None
    if font is None:
        # Without the font, the box of the digits.
        cw = 2.6 * px
        d.rectangle([(w - cw) / 2, top * h, (w + cw) / 2, top * h + 0.727 * px], fill=255)
        return img
    tracking = track * px
    widths = [font.getlength(c) for c in SAMPLE]
    total = sum(widths) + tracking * (len(SAMPLE) - 1)
    ink_top = font.getbbox("0", anchor="ls")[1]
    baseline = top * h - ink_top
    x = (w - total) / 2
    for c, cw in zip(SAMPLE, widths):
        d.text((x, baseline), c, font=font, fill=255, anchor="ls")
        x += cw + tracking
    return img.point(lambda v: 255 if v > 127 else 0)


def luminance(img, glyph_mask, subject_mask):
    """How bright the wallpaper is behind the digits (mean relative luminance,
    0..1): `light` without what the character covers (clock behind) and
    `light_all` with everything (clock in front)."""
    import numpy as np
    a = np.asarray(img, dtype=np.float32) / 255
    a = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
    lum = a @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    g = np.asarray(glyph_mask) > 127
    s = np.asarray(subject_mask) > 127
    clear = g & ~s
    light = float(lum[clear].mean()) if clear.any() else float(lum[g].mean())
    return round(light, 3), round(float(lum[g].mean()), 3)


def make_masks(paths, w, h, clock, clock_s, cache):
    os.environ.setdefault("OMP_NUM_THREADS", "2")
    os.environ["U2NET_HOME"] = DATA
    if not os.path.isfile(MODEL):
        for p in paths:
            emit({"path": p, "missing": "rembg"})
        return
    from PIL import Image, ImageChops
    from rembg import new_session, remove
    ses = new_session("isnet-anime", providers=["CPUExecutionProvider"])
    g = glyphs(w, h, clock)
    total = max(1, g.histogram()[255])
    for p in paths:
        try:
            k = cache_key(p, w, h, clock_s)
            im = Image.open(p)
            im.draft("RGB", (w, h))
            im = im.convert("RGB")
            # The size Qt loads the wallpaper at: covers w×h without cropping.
            s = max(w / im.width, h / im.height)
            sw, sh = max(w, round(im.width * s)), max(h, round(im.height * s))
            im = im.resize((sw, sh), Image.LANCZOS)
            m = remove(im, session=ses, only_mask=True)
            m = m.point(lambda v: 0 if v < FLOOR else v)
            # What is visible: the w×h center, like PreserveAspectCrop.
            left, top = (sw - w) // 2, (sh - h) // 2
            visible = m.crop((left, top, left + w, top + h)).point(lambda v: 255 if v > 127 else 0)
            cover = ImageChops.multiply(g, visible).histogram()[255] / total
            subject = visible.histogram()[255] / (w * h)
            light, light_all = luminance(im.crop((left, top, left + w, top + h)), g, visible)
            png = os.path.join(cache, k + ".png")
            # The mask goes in the alpha (MultiEffect masks with the alpha).
            Image.merge("LA", (Image.new("L", m.size, 255), m)).save(png + ".tmp", "PNG", compress_level=6)
            os.replace(png + ".tmp", png)
            info = {"cover": round(cover, 3), "subject": round(subject, 3), "light": light, "lightAll": light_all}
            with open(os.path.join(cache, k + ".json"), "w") as f:
                json.dump(info, f)
            emit({"path": p, "mask": png, **info})
        except Exception as e:  # a broken image does not stop the others
            emit({"path": p, "error": f"{type(e).__name__}: {e}"})


def main():
    w, h, clock, clock_s, cache, paths = args()
    os.makedirs(cache, exist_ok=True)
    pending = []
    for p in paths:
        try:
            k = cache_key(p, w, h, clock_s)
        except OSError as e:
            emit({"path": p, "error": str(e)})
            continue
        png, js = os.path.join(cache, k + ".png"), os.path.join(cache, k + ".json")
        if os.path.isfile(png) and os.path.isfile(js):
            try:
                with open(js) as f:
                    info = json.load(f)
                # lang-check: legacy-start
                # Cache entries written before the rename keep the old keys.
                for old, new in (("tapa", "cover"), ("sujeto", "subject"), ("luz", "light"), ("luzTodo", "lightAll")):
                    if old in info:
                        info[new] = info.pop(old)
                # lang-check: legacy-end
                emit({"path": p, "mask": png, **info})
                continue
            except (OSError, ValueError):
                pass
        pending.append(p)
    if not pending:
        return
    # The venv python is a link to the system one: it is recognized by sys.prefix.
    if os.path.realpath(sys.prefix) != os.path.realpath(os.path.join(DATA, "venv")):
        if not os.access(VENV_PY, os.X_OK):
            for p in pending:
                emit({"path": p, "missing": "rembg"})
            return
        sys.stdout.flush()
        os.execv(VENV_PY, [VENV_PY, "-I", os.path.abspath(__file__), "--size", f"{w}x{h}",
                           "--clock", clock_s, "--cache", cache, *pending])
    make_masks(pending, w, h, clock, clock_s, cache)


if __name__ == "__main__":
    main()
