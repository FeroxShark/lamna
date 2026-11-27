#!/usr/bin/env bash
# Reads the text of a piece of screen (the "text" mode of capture/Capture.qml,
# `ipc call capture text`): crops the frozen frame, runs it through tesseract
# (Spanish and English), copies the text to the clipboard and notifies with a preview.
#
#   read-text.sh FROZEN GEOMETRY DIR [-q]
#     FROZEN    the monitor png (grim), in physical pixels
#     GEOMETRY  the crop, as magick wants it: WIDTHxHEIGHT+X+Y
#     DIR       where to leave the crop (text.png, overwritten each time)
#     -q        no notification (the right click of the selector: the TextWindow
#               popup is the notice, and it reads the text from stdout)
#
# Exits 0 with the text on stdout (empty if there was no text in that zone: it
# notifies and does not touch the clipboard). If it could not, it exits non-zero
# and the last line of the error says what happened in one sentence: Capture.qml
# shows it in a notification (those two own sentences are fixed English texts
# that it translates). The titles of this script's notices come translated from
# Capture.qml in OCR_EMPTY_TITLE, OCR_EMPTY_BODY and OCR_COPIED_TITLE.
# 3 = tesseract missing, 4 = languages missing,
# 127 = another program missing (bash says which).
set -euo pipefail

frozen="$1"
geometry="$2"
dir="$3"
quiet=0
[[ ${4:-} == -q ]] && quiet=1
langs=(spa eng)

if ! command -v tesseract >/dev/null 2>&1; then
    echo "tesseract: command not found" >&2
    exit 3
fi
installed="$(tesseract --list-langs 2>/dev/null || true)"
missing=()
for lang in "${langs[@]}"; do
    grep -qx "$lang" <<<"$installed" || missing+=("tesseract-data-$lang")
done
if ((${#missing[@]})); then
    echo "Missing tesseract languages. Install them with: sudo pacman -S ${missing[*]}" >&2
    exit 4
fi

mkdir -p "$dir"
crop="$dir/text.png"

# Tesseract reads dark text on light best, and letters bigger than a screen's:
# gray, inverted if the crop is dark, and doubled if it is not huge (a whole 1080p
# monitor fits; a 4K one does not).
magick "$frozen" -crop "$geometry" +repage -colorspace Gray -depth 8 "$crop"
read -r dark small < <(magick "$crop" -format '%[fx:mean<0.5?1:0] %[fx:w*h<=2200000?1:0]\n' info:)
adjust=()
[[ $dark == 1 ]] && adjust+=(-negate)
[[ $small == 1 ]] && adjust+=(-resize 200%)
if ((${#adjust[@]})); then
    magick "$crop" "${adjust[@]}" "$crop"
fi

# nice: reading must not take CPU from the shell. What tesseract says on stderr
# (resolution warnings) only matters if it fails.
warnings="$(mktemp)"
trap 'rm -f "$warnings"' EXIT
list="$(IFS=+; echo "${langs[*]}")"
if ! text="$(nice timeout 30 tesseract "$crop" - -l "$list" 2>"$warnings")"; then
    cat "$warnings" >&2
    echo "tesseract could not read the crop." >&2
    exit 1
fi

# Without the form feed at the end, no trailing spaces or empty lines at the edges,
# and no spaces before the first one.
text="${text//$'\f'/}"
text="$(sed -e 's/[[:space:]]*$//' <<<"$text" | sed -e '/./,$!d')"
text="${text#"${text%%[![:space:]]*}"}"

notify() {
    ((quiet)) && return 0
    timeout 3 notify-send -a capture "$@" 2>/dev/null || true
}

if [[ -z $text ]]; then
    notify "${OCR_EMPTY_TITLE:-No text found}" "${OCR_EMPTY_BODY:-Try a tighter area around the letters.}"
    exit 0
fi

# wl-copy stays alive serving the clipboard and holds the stdout and stderr it
# inherits (measured: stderr is held until another copy happens). Give it our
# stderr file, so Capture.qml does not wait for them.
printf '%s' "$text" | wl-copy --type text/plain >/dev/null 2>"$warnings" || {
    code=$?
    cat "$warnings" >&2
    exit "$code"
}

# The preview: one line, cut, and so the notice does not take a < or & from the
# text as markup.
preview="$(tr -s '[:space:]' ' ' <<<"$text")"
preview="${preview% }"
if ((${#preview} > 140)); then
    preview="${preview:0:140}…"
fi
# (Quoted: since bash 5.2 a loose & in the replacement means "what matched".)
preview="${preview//&/"&amp;"}"
preview="${preview//</"&lt;"}"
preview="${preview//>/"&gt;"}"
notify "${OCR_COPIED_TITLE:-Text copied}" "$preview"

printf '%s\n' "$text"
