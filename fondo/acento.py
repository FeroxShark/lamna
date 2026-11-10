#!/usr/bin/env python3
"""El acento del shell sacado de una imagen: su color dominante.

Uso: acento.py IMAGEN  ->  imprime "#rrggbb" (o nada si no se pudo leer).

La imagen se achica a 96 px y se cuantiza a 6 colores (median cut); gana el
que más píxeles tiene. Se respeta su tono y saturación y solo se lleva la
luminosidad a un rango legible sobre el vidrio oscuro del shell (0,55 a
0,78), así un fondo oscuro no da un acento negro. Corre en otro proceso:
el hilo de UI nunca abre la imagen.
"""
import colorsys
import sys

from PIL import Image

L_MIN, L_MAX = 0.55, 0.78


def dominante(ruta: str) -> str:
    with Image.open(ruta) as im:
        im = im.convert("RGB")
        im.thumbnail((96, 96))
        q = im.quantize(colors=6, method=Image.Quantize.MEDIANCUT)
        paleta = q.getpalette()
        cuenta, idx = max(q.getcolors())
        r, g, b = paleta[idx * 3: idx * 3 + 3]
    h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
    l = min(max(l, L_MIN), L_MAX)
    r, g, b = colorsys.hls_to_rgb(h, l, s)
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


if __name__ == "__main__":
    try:
        print(dominante(sys.argv[1]))
    except Exception as e:  # noqa: BLE001 - una imagen rota no tiene que romper nada
        print(f"acento.py: {e}", file=sys.stderr)
