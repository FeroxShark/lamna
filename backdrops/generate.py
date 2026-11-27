#!/usr/bin/env python3
"""Generates the three legibility test backdrops (SMOOTHNESS §6.1).

    python3 backdrops/generate.py               generates all of them
    python3 backdrops/generate.py --if-missing  only the missing ones

Writes light.png, dark.png and saturated.png (1920x1080) in this folder.
Everything comes from fixed seeds: running it again gives the same files. There
are no photos or anything downloaded.

- light: almost white, with soft barely gray and warm blotches. The worst case
  for light text and thin glass.
- dark: almost black, with barely lighter blotches. The worst case for dark
  text and shadows.
- saturated: full saturation colors that change fast, with fine noise, stripes
  and dots on top. The worst case for reading anything.

Needs numpy and Pillow.
"""

from pathlib import Path

import numpy as np
from PIL import Image

W, H = 1920, 1080
HERE = Path(__file__).resolve().parent


def field(rng, cells_x, cells_y):
    """Smooth noise in [0, 1]: a small random grid, upscaled with bicubic."""
    small = rng.random((cells_y, cells_x)).astype(np.float32)
    img = Image.fromarray(small, mode="F").resize((W, H), Image.Resampling.BICUBIC)
    a = np.asarray(img)
    return (a - a.min()) / (a.max() - a.min())


def save(name, rgb):
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    Image.fromarray(rgb, mode="RGB").save(HERE / f"{name}.png", optimize=True)


def light():
    rng = np.random.default_rng(1)
    base = np.array([246, 245, 242], np.float32)
    cool = np.array([-14, -10, -2], np.float32)  # towards a bluish gray
    warm = np.array([0, -4, -12], np.float32)  # towards a cream
    a = field(rng, 6, 4)[..., None]
    b = field(rng, 5, 3)[..., None]
    rgb = base + cool * a + warm * b
    # Pure white areas: where light glass disappears.
    white = np.clip((field(rng, 4, 3) - 0.6) * 4, 0, 1)[..., None]
    rgb = rgb * (1 - white) + 255 * white
    save("light", rgb)


def dark():
    rng = np.random.default_rng(2)
    base = np.array([7, 8, 11], np.float32)
    glow = np.array([14, 14, 20], np.float32)
    a = field(rng, 6, 4)[..., None]
    rgb = base + glow * a ** 2
    # Pure black areas: where the shadow is not seen.
    black = np.clip((field(rng, 4, 3) - 0.6) * 4, 0, 1)[..., None]
    rgb = rgb * (1 - black)
    save("dark", rgb)


def saturated():
    rng = np.random.default_rng(3)
    # Hue going several times around the circle: pure colors that change fast.
    hue = (field(rng, 14, 8) * 3 + field(rng, 40, 22) * 0.6) % 1.0
    value = 0.55 + 0.45 * field(rng, 30, 17)
    h6 = hue * 6
    c = value
    x = c * (1 - np.abs(h6 % 2 - 1))
    z = np.zeros_like(c)
    sector = h6.astype(np.int32) % 6
    r = np.choose(sector, [c, x, z, z, x, c])
    g = np.choose(sector, [x, c, c, x, z, z])
    b = np.choose(sector, [z, z, x, c, c, x])
    rgb = np.stack([r, g, b], axis=-1) * 255

    yy, xx = np.mgrid[0:H, 0:W]
    # Thin diagonal stripes, white and black: hard edges behind the text.
    stripes = ((xx + yy) // 3) % 9
    rgb[stripes == 0] = 255
    rgb[stripes == 4] = 0
    # One pixel dots and noise.
    dots = rng.random((H, W)) < 0.04
    rgb[dots] = rng.integers(0, 256, (int(dots.sum()), 3))
    rgb += rng.normal(0, 18, (H, W, 1))
    save("saturated", rgb)


if __name__ == "__main__":
    import sys

    only_missing = "--if-missing" in sys.argv[1:] or "--si-faltan" in sys.argv[1:]  # lang-check: no
    for generate in (light, dark, saturated):
        if only_missing and (HERE / f"{generate.__name__}.png").exists():
            continue
        generate()
