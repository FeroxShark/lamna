#!/usr/bin/env python3
"""Genera los tres fondos de prueba de legibilidad (SMOOTHNESS §6.1).

    python3 backdrops/generate.py              los genera todos
    python3 backdrops/generate.py --si-faltan  solo los que no están

Escribe claro.png, oscuro.png y saturado.png (1920x1080) en esta carpeta. Todo
sale de semillas fijas: correrlo de nuevo da los mismos archivos. No hay fotos
ni nada descargado.

- claro: casi blanco, con manchas suaves apenas grises y cálidas. El peor caso
  para texto claro y vidrio fino.
- oscuro: casi negro, con manchas apenas más claras. El peor caso para texto
  oscuro y para sombras.
- saturado: colores a saturación plena que cambian rápido, con ruido fino,
  rayas y puntos encima. El peor caso para leer cualquier cosa.

Necesita numpy y Pillow.
"""

from pathlib import Path

import numpy as np
from PIL import Image

W, H = 1920, 1080
HERE = Path(__file__).resolve().parent


def campo(rng, celdas_x, celdas_y):
    """Ruido suave en [0, 1]: una grilla chica al azar, agrandada con bicúbica."""
    chico = rng.random((celdas_y, celdas_x)).astype(np.float32)
    img = Image.fromarray(chico, mode="F").resize((W, H), Image.Resampling.BICUBIC)
    a = np.asarray(img)
    return (a - a.min()) / (a.max() - a.min())


def guardar(nombre, rgb):
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    Image.fromarray(rgb, mode="RGB").save(HERE / f"{nombre}.png", optimize=True)


def claro():
    rng = np.random.default_rng(1)
    base = np.array([246, 245, 242], np.float32)
    tinte = np.array([-14, -10, -2], np.float32)  # hacia un gris azulado
    calido = np.array([0, -4, -12], np.float32)  # hacia un crema
    a = campo(rng, 6, 4)[..., None]
    b = campo(rng, 5, 3)[..., None]
    rgb = base + tinte * a + calido * b
    # Zonas de blanco puro: donde el vidrio claro desaparece.
    blanco = np.clip((campo(rng, 4, 3) - 0.6) * 4, 0, 1)[..., None]
    rgb = rgb * (1 - blanco) + 255 * blanco
    guardar("claro", rgb)


def oscuro():
    rng = np.random.default_rng(2)
    base = np.array([7, 8, 11], np.float32)
    luz = np.array([14, 14, 20], np.float32)
    a = campo(rng, 6, 4)[..., None]
    rgb = base + luz * a ** 2
    # Zonas de negro puro: donde la sombra no se ve.
    negro = np.clip((campo(rng, 4, 3) - 0.6) * 4, 0, 1)[..., None]
    rgb = rgb * (1 - negro)
    guardar("oscuro", rgb)


def saturado():
    rng = np.random.default_rng(3)
    # Tono que da varias vueltas al círculo: colores puros que cambian rápido.
    tono = (campo(rng, 14, 8) * 3 + campo(rng, 40, 22) * 0.6) % 1.0
    brillo = 0.55 + 0.45 * campo(rng, 30, 17)
    h6 = tono * 6
    c = brillo
    x = c * (1 - np.abs(h6 % 2 - 1))
    z = np.zeros_like(c)
    sector = h6.astype(np.int32) % 6
    r = np.choose(sector, [c, x, z, z, x, c])
    g = np.choose(sector, [x, c, c, x, z, z])
    b = np.choose(sector, [z, z, x, c, c, x])
    rgb = np.stack([r, g, b], axis=-1) * 255

    yy, xx = np.mgrid[0:H, 0:W]
    # Rayas finas en diagonal, blancas y negras: bordes duros detrás del texto.
    rayas = ((xx + yy) // 3) % 9
    rgb[rayas == 0] = 255
    rgb[rayas == 4] = 0
    # Puntos y ruido de un píxel.
    puntos = rng.random((H, W)) < 0.04
    rgb[puntos] = rng.integers(0, 256, (int(puntos.sum()), 3))
    rgb += rng.normal(0, 18, (H, W, 1))
    guardar("saturado", rgb)


if __name__ == "__main__":
    import sys

    solo_faltantes = "--if-missing" in sys.argv[1:] or "--si-faltan" in sys.argv[1:]  # lang-check: no
    for generar in (claro, oscuro, saturado):
        if solo_faltantes and (HERE / f"{generar.__name__}.png").exists():
            continue
        generar()
