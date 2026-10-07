#!/usr/bin/env bash
# Lista las imágenes de un directorio (jpg, jpeg, png, sin recursión) y se
# asegura de que cada una tenga su miniatura en el caché. Lo corre
# fondo/Fondos.qml en un proceso aparte; imprime una línea por imagen,
# "ruta<TAB>miniatura", primero las que ya tienen miniatura al día y después
# cada una a medida que la genera (con magick; sin magick la miniatura queda
# vacía y la vista carga el original achicado).
#
#   miniaturas.sh <directorio> <caché> <ANCHOxALTO>
#
# La miniatura se llama con el md5 de la ruta (el mismo que da Qt.md5 en
# QML), y se rehace si la imagen es más nueva que ella.
set -u
dir=$1 cache=$2 size=$3
mkdir -p "$cache"
shopt -s nullglob nocaseglob
pending=()
for f in "$dir"/*.jpg "$dir"/*.jpeg "$dir"/*.png; do
    key=$(printf %s "$f" | md5sum | cut -c1-32)
    t="$cache/$key.jpg"
    if [[ -f $t && ! $f -nt $t ]]; then
        printf '%s\t%s\n' "$f" "$t"
    else
        pending+=("$f")
    fi
done
for f in "${pending[@]}"; do
    key=$(printf %s "$f" | md5sum | cut -c1-32)
    t="$cache/$key.jpg"
    if command -v magick >/dev/null 2>&1 \
        && magick "$f[0]" -auto-orient -resize "${size}^" -gravity center -extent "$size" -quality 88 "$t" 2>/dev/null; then
        printf '%s\t%s\n' "$f" "$t"
    else
        printf '%s\t%s\n' "$f" ""
    fi
done
