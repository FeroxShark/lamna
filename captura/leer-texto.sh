#!/usr/bin/env bash
# Lee el texto de un pedazo de pantalla (el modo "texto" de captura/Captura.qml,
# `ipc call captura texto`): recorta el congelado, lo pasa por tesseract
# (español e inglés), copia el texto al portapapeles y avisa con un adelanto.
#
#   leer-texto.sh CONGELADO GEOMETRIA CARPETA [-q]
#     CONGELADO   el png del monitor (grim), en píxeles físicos
#     GEOMETRIA   el recorte, como lo quiere magick: ANCHOxALTO+X+Y
#     CARPETA     dónde dejar el recorte (texto.png, se pisa cada vez)
#     -q          sin notificación (el click derecho del selector: el aviso es
#                 la ventanita de TextoWindow, que lee el texto por la salida)
#
# Sale 0 con el texto por la salida (vacía si en esa zona no había texto: avisa
# y no toca el portapapeles). Si no pudo, sale distinto de 0 y la última línea
# del error dice qué pasó en una oración: Captura.qml la muestra en una
# notificación. 3 = falta tesseract, 4 = faltan idiomas, 127 = falta otro
# programa (bash dice cuál).
set -euo pipefail

congelado="$1"
geometria="$2"
carpeta="$3"
silencio=0
[[ ${4:-} == -q ]] && silencio=1
idiomas=(spa eng)

if ! command -v tesseract >/dev/null 2>&1; then
    echo "Falta el programa tesseract. Se instala con: sudo pacman -S tesseract tesseract-data-spa tesseract-data-eng" >&2
    exit 3
fi
instalados="$(tesseract --list-langs 2>/dev/null || true)"
faltan=()
for idioma in "${idiomas[@]}"; do
    grep -qx "$idioma" <<<"$instalados" || faltan+=("tesseract-data-$idioma")
done
if ((${#faltan[@]})); then
    echo "Faltan idiomas de tesseract. Se instalan con: sudo pacman -S ${faltan[*]}" >&2
    exit 4
fi

mkdir -p "$carpeta"
recorte="$carpeta/texto.png"

# A tesseract le va mejor el texto oscuro sobre claro y letras más grandes
# que las de una pantalla: en gris, invertido si el recorte es oscuro, y al
# doble si no es enorme (un monitor entero de 1080p entra; uno de 4K, no).
magick "$congelado" -crop "$geometria" +repage -colorspace Gray -depth 8 "$recorte"
read -r oscuro chico < <(magick "$recorte" -format '%[fx:mean<0.5?1:0] %[fx:w*h<=2200000?1:0]\n' info:)
ajustes=()
[[ $oscuro == 1 ]] && ajustes+=(-negate)
[[ $chico == 1 ]] && ajustes+=(-resize 200%)
if ((${#ajustes[@]})); then
    magick "$recorte" "${ajustes[@]}" "$recorte"
fi

# nice: que leer no le saque CPU al shell. Lo que tesseract dice por el error
# (avisos de resolución) solo importa si falla.
avisos="$(mktemp)"
trap 'rm -f "$avisos"' EXIT
lista="$(IFS=+; echo "${idiomas[*]}")"
if ! texto="$(nice timeout 30 tesseract "$recorte" - -l "$lista" 2>"$avisos")"; then
    cat "$avisos" >&2
    echo "tesseract no pudo leer el recorte." >&2
    exit 1
fi

# Sin el salto de página del final, sin espacios colgando ni renglones vacíos
# en las puntas, ni espacios delante del primero.
texto="${texto//$'\f'/}"
texto="$(sed -e 's/[[:space:]]*$//' <<<"$texto" | sed -e '/./,$!d')"
texto="${texto#"${texto%%[![:space:]]*}"}"

avisar() {
    ((silencio)) && return 0
    timeout 3 notify-send -a captura "$@" 2>/dev/null || true
}

if [[ -z $texto ]]; then
    avisar "No se encontró texto" "Probá con un área más ajustada a las letras."
    exit 0
fi

# wl-copy queda vivo sirviendo el portapapeles y se lleva abiertas la salida y
# el error que herede (medido: el error lo retiene hasta que otro copia). Que
# no sean los de este script, así Captura.qml no se queda esperándolos.
printf '%s' "$texto" | wl-copy --type text/plain >/dev/null 2>"$avisos" || {
    codigo=$?
    cat "$avisos" >&2
    exit "$codigo"
}

# El adelanto: en un renglón, cortado, y sin que el aviso tome un < o un &
# del texto como marcado.
adelanto="$(tr -s '[:space:]' ' ' <<<"$texto")"
adelanto="${adelanto% }"
if ((${#adelanto} > 140)); then
    adelanto="${adelanto:0:140}…"
fi
# (Entre comillas: desde bash 5.2 un & suelto en el reemplazo es "lo que
# coincidió".)
adelanto="${adelanto//&/"&amp;"}"
adelanto="${adelanto//</"&lt;"}"
adelanto="${adelanto//>/"&gt;"}"
avisar "Texto copiado" "$adelanto"

printf '%s\n' "$texto"
