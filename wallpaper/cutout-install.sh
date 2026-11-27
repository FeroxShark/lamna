#!/usr/bin/env bash
# Installs what wallpaper/cutout.py needs (the wallpaper's character cut out so
# the lock clock stays behind it: docs/bloqueo.md, "Profundidad"): its own
# Python environment with rembg and onnxruntime (on the CPU) and the
# isnet-anime model, all in ~/.local/share/shell/cutout. No sudo and no system
# packages touched; can be run again (does not redo what is already there).
# Takes ~760 MB (the model, ~170). To remove it, delete that folder: the lock
# screen puts the clock back in front.
#
#   wallpaper/cutout-install.sh            install or complete
#   wallpaper/cutout-install.sh --check    says whether it is there and where
set -euo pipefail

data_base="${XDG_DATA_HOME:-$HOME/.local/share}/shell"
dir="$data_base/cutout"
# lang-check: legacy-start
[[ -d "$dir" || ! -d "$data_base/recorte" ]] || dir="$data_base/recorte"
# lang-check: legacy-end
venv="$dir/venv"
model="$dir/models/isnet-anime/isnet-anime.onnx"
# The version it was tested with (2026-11-15); another may change the cutout.
rembg="rembg==2.0.87"

if [[ ${1:-} == --check || ${1:-} == --mirar ]]; then # lang-check: no
    [[ -x $venv/bin/python ]] && echo "venv: $venv" || echo "venv: missing"
    [[ -s $model ]] && echo "model: $model" || echo "model: missing"
    exit 0
fi

mkdir -p "$dir"
if [[ ! -x $venv/bin/python ]]; then
    echo "creating the environment in $venv"
    python3 -m venv "$venv"
fi
if ! "$venv/bin/python" -I -c 'import rembg, onnxruntime' 2>/dev/null; then
    echo "installing $rembg and onnxruntime (CPU)"
    "$venv/bin/python" -m pip install --quiet --disable-pip-version-check "$rembg" onnxruntime pillow
fi
if [[ ! -s $model ]]; then
    echo "downloading the isnet-anime model"
    U2NET_HOME="$dir" "$venv/bin/python" -I -c '
from rembg import new_session
new_session("isnet-anime", providers=["CPUExecutionProvider"])'
fi
[[ -s $model ]] || { echo "the model did not end up in $model" >&2; exit 1; }
echo "done: $dir"
