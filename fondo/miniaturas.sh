#!/usr/bin/env bash
# Lista lo que tiene el selector de fondos (fondo/Fondos.qml) y se asegura de
# que cada cosa tenga su miniatura en el caché. Lo corre Fondos en un proceso
# aparte; imprime una línea por entrada, "ruta<TAB>miniatura[<TAB>nombre]",
# primero las que ya están al día y después cada una a medida que la genera
# (con magick; sin magick la miniatura queda vacía y la vista carga la
# original achicada).
#
#   miniaturas.sh <directorio> <caché> <ANCHOxALTO>
#
# Qué entra:
#  - imágenes (jpg, jpeg, png) de la raíz del directorio, sin recursión.
#  - videos (mp4, webm, mkv, mov, m4v) de <directorio>/videos. ffmpeg saca un
#    frame (el segundo 1; el primero si el video es más corto) a
#    <caché>/videos/<md5 del video>.jpg. Ese frame es lo que se pone de fondo
#    (el shell no reproduce video) y el nombre que se muestra es el del video.
#    Un "video-<nombre>.png" de la raíz (el póster de fondo-video) se saltea
#    si existe videos/<nombre>.<ext>, así el video no sale dos veces.
#
# La miniatura se llama con el md5 de la ruta (el mismo que da Qt.md5 en QML)
# y se rehace si su origen es más nuevo.
set -u
dir=$1 cache=$2 size=$3
videos=$dir/videos
VIDEO_EXTS=(mp4 webm mkv mov m4v)
mkdir -p "$cache/videos"
shopt -s nullglob nocaseglob

key() { printf %s "$1" | md5sum | cut -c1-32; }

# ¿Hay un video con ese nombre (sin extensión) en videos/?
hay_video() {
    local e
    for e in "${VIDEO_EXTS[@]}"; do
        [[ -f "$videos/$1.$e" ]] && return 0
    done
    return 1
}

# ¿La miniatura (2°) existe y es más nueva que su origen (1°)?
al_dia() {
    [[ -f $2 && ! $1 -nt $2 ]]
}

# Saca el frame de $1 a $2. ffmpeg sale con código 0 y sin escribir nada si el
# video dura menos que el -ss (pasa con los loops cortos): por eso se mira el
# archivo y no el código.
frame() {
    local tmp="$2.tmp.jpg"
    ffmpeg -loglevel error -y -ss 1 -i "$1" -frames:v 1 -q:v 3 "$tmp" 2>/dev/null || true
    if [[ ! -s $tmp ]]; then
        ffmpeg -loglevel error -y -i "$1" -frames:v 1 -q:v 3 "$tmp" 2>/dev/null || true
    fi
    if [[ -s $tmp ]]; then mv -f "$tmp" "$2"; else rm -f "$tmp"; fi
    [[ -s $2 ]]
}

# Miniatura de $1 en $2; imprime solo si la hizo.
miniatura() {
    command -v magick >/dev/null 2>&1 \
        && magick "$1[0]" -auto-orient -resize "${size}^" -gravity center -extent "$size" -quality 88 "$2" 2>/dev/null
}

pending=()   # imágenes sin miniatura al día
vids=()      # videos sin frame o sin miniatura al día

for f in "$dir"/*.jpg "$dir"/*.jpeg "$dir"/*.png; do
    b=${f##*/}
    if [[ ${b,,} == video-* ]]; then
        stem=${b:6}
        stem=${stem%.*}
        hay_video "$stem" && continue
    fi
    t="$cache/$(key "$f").jpg"
    if al_dia "$f" "$t"; then
        printf '%s\t%s\n' "$f" "$t"
    else
        pending+=("$f")
    fi
done

for e in "${VIDEO_EXTS[@]}"; do
    for v in "$videos"/*."$e"; do
        still="$cache/videos/$(key "$v").jpg"
        t="$cache/$(key "$still").jpg"
        if al_dia "$v" "$still" && al_dia "$still" "$t"; then
            printf '%s\t%s\t%s\n' "$still" "$t" "${v##*/}"
        else
            vids+=("$v")
        fi
    done
done

for f in "${pending[@]}"; do
    t="$cache/$(key "$f").jpg"
    if miniatura "$f" "$t"; then
        printf '%s\t%s\n' "$f" "$t"
    else
        printf '%s\t\n' "$f"
    fi
done

for v in "${vids[@]}"; do
    still="$cache/videos/$(key "$v").jpg"
    al_dia "$v" "$still" || frame "$v" "$still" || continue
    t="$cache/$(key "$still").jpg"
    if miniatura "$still" "$t"; then
        printf '%s\t%s\t%s\n' "$still" "$t" "${v##*/}"
    else
        printf '%s\t\t%s\n' "$still" "${v##*/}"
    fi
done
