#!/usr/bin/env bash
# Baja las fuentes candidatas del probador de fuentes (debug/FontLab.qml) a
# fonts/candidatas/, que no se commitea. No instala nada en el sistema: el
# shell las carga de esa carpeta con FontLoader.
#
#   ./fonts/bajar.sh
#
# Se puede correr las veces que haga falta: lo que ya está no se baja de nuevo.
# Al final escribe candidatas/indice.json, que es la lista que lee el
# probador. Si el shell está corriendo, las toma en el momento.
#
# Para sumar una candidata, agregá una línea `candidata` más abajo y corré
# esto otra vez:
#
#   candidata "Nombre" "Licencia" "cómo es, en pocas palabras" "URL del archivo"
#
# Requisitos (CLAUDE.md §6, Fase 2): dígitos tabulares, variable (un solo
# archivo con el eje de peso), buena lectura en 1080p y licencia libre (OFL o
# parecida; "gratis para uso personal" no sirve). La URL tiene que ser del
# autor o de Google Fonts. Los dígitos no hace falta creerle a la ficha: el
# probador los mide y marca la fuente si no son tabulares.
set -euo pipefail

aca="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
destino="$aca/candidatas"
indice="$destino/indice.json"

# Repo oficial de Google Fonts, fijado a un commit para que siempre baje lo
# mismo. La licencia de cada una está al lado del archivo, en OFL.txt.
gf="https://raw.githubusercontent.com/google/fonts/7085eb89a950e85db5b166b7a58d414544b4140c/ofl"

entradas=()
fallaron=0

candidata() {
    local nombre="$1" licencia="$2" nota="$3" url="$4"
    local archivo="${url##*/}"

    if [[ "$nombre$licencia$nota$url" == *[\"\\]* ]]; then
        echo "✗ $nombre: sin comillas ni barras invertidas en los datos" >&2
        fallaron=1
        return
    fi
    if [[ ! -s "$destino/$archivo" ]]; then
        # --globoff: los nombres traen corchetes ([wght]) y curl los expandiría.
        if ! curl --fail --silent --show-error --location --globoff \
            --output "$destino/$archivo.parcial" "$url"; then
            rm -f "$destino/$archivo.parcial"
            echo "✗ $nombre: no se pudo bajar $url" >&2
            fallaron=1
            return
        fi
        mv "$destino/$archivo.parcial" "$destino/$archivo"
        echo "↓ $nombre"
    else
        echo "✓ $nombre"
    fi
    entradas+=("  {\"nombre\": \"$nombre\", \"archivo\": \"$archivo\", \"licencia\": \"$licencia\", \"nota\": \"$nota\", \"url\": \"$url\"}")
}

mkdir -p "$destino"

# Inter no está acá: es la referencia y ya está instalada en el sistema.
#
# Todas pasaron la medición de dígitos tabulares (2026-10-06). Quedaron afuera
# por no pasarla, aunque la ficha diga otra cosa: SN Pro, Albert Sans, DM Sans
# y Wix Madefor Text.
candidata "Geist"           "OFL-1.1" "suiza, técnica, precisa"        "$gf/geist/Geist[wght].ttf"
candidata "Figtree"         "OFL-1.1" "geométrica y amable"            "$gf/figtree/Figtree[wght].ttf"
candidata "Manrope"         "OFL-1.1" "moderna, ancha, con carácter"   "$gf/manrope/Manrope[wght].ttf"
candidata "Hanken Grotesk"  "OFL-1.1" "neutra y cálida"                "$gf/hankengrotesk/HankenGrotesk[wght].ttf"
candidata "Onest"           "OFL-1.1" "suave, de trazo abierto"        "$gf/onest/Onest[wght].ttf"
candidata "Mona Sans"       "OFL-1.1" "grotesca con personalidad"      "$gf/monasans/MonaSans[wdth,wght].ttf"
candidata "Instrument Sans" "OFL-1.1" "angosta y elegante"             "$gf/instrumentsans/InstrumentSans[wdth,wght].ttf"
candidata "Reddit Sans"     "OFL-1.1" "pensada para texto chico"       "$gf/redditsans/RedditSans[wght].ttf"
candidata "Nunito"          "OFL-1.1" "redonda de verdad"              "$gf/nunito/Nunito[wght].ttf"

{
    echo "["
    for i in "${!entradas[@]}"; do
        if (( i < ${#entradas[@]} - 1 )); then
            echo "${entradas[$i]},"
        else
            echo "${entradas[$i]}"
        fi
    done
    echo "]"
} > "$indice.parcial"
mv "$indice.parcial" "$indice"

echo "${#entradas[@]} candidatas en $destino"
exit "$fallaron"
