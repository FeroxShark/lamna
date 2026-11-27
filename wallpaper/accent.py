#!/usr/bin/env python3
"""The shell accent taken from an image: its dominant color.

Usage: accent.py IMAGE  ->  prints "#rrggbb" (or nothing if unreadable).

The image is shrunk to 96 px and quantized to 6 colors (median cut); the one
with the most pixels wins. Its hue and saturation are kept and only the
lightness is brought into a range readable on the shell's dark glass (0.55 to
0.78), so a dark wallpaper does not give a black accent. Runs in another
process: the UI thread never opens the image.
"""
import colorsys
import sys

from PIL import Image

L_MIN, L_MAX = 0.55, 0.78


def dominant(path: str) -> str:
    with Image.open(path) as im:
        im = im.convert("RGB")
        im.thumbnail((96, 96))
        q = im.quantize(colors=6, method=Image.Quantize.MEDIANCUT)
        palette = q.getpalette()
        _count, idx = max(q.getcolors())
        r, g, b = palette[idx * 3: idx * 3 + 3]
    h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
    l = min(max(l, L_MIN), L_MAX)
    r, g, b = colorsys.hls_to_rgb(h, l, s)
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


if __name__ == "__main__":
    try:
        print(dominant(sys.argv[1]))
    except Exception as e:  # noqa: BLE001 - a broken image must not break anything
        print(f"accent.py: {e}", file=sys.stderr)
