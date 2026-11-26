#!/usr/bin/env bash
# Instala lo que necesita fondo/recorte.py (el personaje del fondo recortado,
# para que el reloj del bloqueo quede detrás: docs/bloqueo.md, "Profundidad"):
# un entorno de Python propio con rembg y onnxruntime (en la CPU) y el modelo
# isnet-anime, todo en ~/.local/share/shell/recorte. Sin sudo y sin tocar los
# paquetes del sistema; se puede correr de nuevo (no rehace lo que ya está).
# Ocupa ~760 MB (el modelo, ~170). Para sacarlo, borrá esa carpeta: el
# bloqueo vuelve a poner el reloj adelante.
#
#   fondo/recorte-instalar.sh            instala o completa
#   fondo/recorte-instalar.sh --mirar    dice si está y dónde
set -euo pipefail

data_base="${XDG_DATA_HOME:-$HOME/.local/share}/shell"
dir="$data_base/cutout"
# lang-check: legacy-start
[[ -d "$dir" || ! -d "$data_base/recorte" ]] || dir="$data_base/recorte"
# lang-check: legacy-end
venv="$dir/venv"
modelo="$dir/models/isnet-anime/isnet-anime.onnx"
# La versión con la que se probó (2026-11-15); otra puede cambiar el recorte.
rembg="rembg==2.0.87"

if [[ ${1:-} == --check || ${1:-} == --mirar ]]; then # lang-check: no
    [[ -x $venv/bin/python ]] && echo "venv: $venv" || echo "venv: falta"
    [[ -s $modelo ]] && echo "modelo: $modelo" || echo "modelo: falta"
    exit 0
fi

mkdir -p "$dir"
if [[ ! -x $venv/bin/python ]]; then
    echo "creando el entorno en $venv"
    python3 -m venv "$venv"
fi
if ! "$venv/bin/python" -I -c 'import rembg, onnxruntime' 2>/dev/null; then
    echo "instalando $rembg y onnxruntime (CPU)"
    "$venv/bin/python" -m pip install --quiet --disable-pip-version-check "$rembg" onnxruntime pillow
fi
if [[ ! -s $modelo ]]; then
    echo "bajando el modelo isnet-anime"
    U2NET_HOME="$dir" "$venv/bin/python" -I -c '
from rembg import new_session
new_session("isnet-anime", providers=["CPUExecutionProvider"])'
fi
[[ -s $modelo ]] || { echo "no quedó el modelo en $modelo" >&2; exit 1; }
echo "listo: $dir"
