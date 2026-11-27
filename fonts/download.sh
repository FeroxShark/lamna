#!/usr/bin/env bash
# Downloads the candidate fonts of the font tester (debug/FontLab.qml) into
# fonts/candidates/, which is not committed. It installs nothing system-wide:
# the shell loads them from that folder with FontLoader.
#
#   ./fonts/download.sh
#
# It can be run as many times as needed: what is already there is not
# downloaded again. At the end it writes candidates/index.json, the list the
# tester reads. If the shell is running, it picks them up right away.
#
# To add a candidate, add a `candidate` line further down and run this again:
#
#   candidate "Name" "License" "what it is like, in a few words" "file URL"
#
# Requirements (CLAUDE.md §6, Phase 2): tabular digits, variable (a single file
# with the weight axis), good reading at 1080p and a free license (OFL or
# similar; "free for personal use" does not count). The URL has to be the
# author's or Google Fonts'. No need to trust the spec sheet on digits: the
# tester measures them and flags the font if they are not tabular.
set -euo pipefail

here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
dest="$here/candidates"
index="$dest/index.json"

# Official Google Fonts repo, pinned to a commit so it always downloads the
# same. Each font's license is next to the file, in OFL.txt.
gf="https://raw.githubusercontent.com/google/fonts/7085eb89a950e85db5b166b7a58d414544b4140c/ofl"

entries=()
failed=0

candidate() {
    local name="$1" license="$2" note="$3" url="$4"
    local file="${url##*/}"

    if [[ "$name$license$note$url" == *[\"\\]* ]]; then
        echo "✗ $name: no quotes or backslashes in the data" >&2
        failed=1
        return
    fi
    if [[ ! -s "$dest/$file" ]]; then
        # --globoff: the names carry brackets ([wght]) and curl would expand them.
        if ! curl --fail --silent --show-error --location --globoff \
            --output "$dest/$file.part" "$url"; then
            rm -f "$dest/$file.part"
            echo "✗ $name: could not download $url" >&2
            failed=1
            return
        fi
        mv "$dest/$file.part" "$dest/$file"
        echo "↓ $name"
    else
        echo "✓ $name"
    fi
    entries+=("  {\"name\": \"$name\", \"file\": \"$file\", \"license\": \"$license\", \"note\": \"$note\", \"url\": \"$url\"}")
}

mkdir -p "$dest"

# Inter is not here: it is the reference and is already installed system-wide.
#
# All of them passed the tabular digit measurement (2026-10-06). Left out for
# not passing it, whatever the spec sheet says: SN Pro, Albert Sans, DM Sans
# and Wix Madefor Text.
candidate "Geist"           "OFL-1.1" "swiss, technical, precise"        "$gf/geist/Geist[wght].ttf"
candidate "Figtree"         "OFL-1.1" "geometric and friendly"            "$gf/figtree/Figtree[wght].ttf"
candidate "Manrope"         "OFL-1.1" "modern, wide, with character"   "$gf/manrope/Manrope[wght].ttf"
candidate "Hanken Grotesk"  "OFL-1.1" "neutral and warm"                "$gf/hankengrotesk/HankenGrotesk[wght].ttf"
candidate "Onest"           "OFL-1.1" "soft, open strokes"        "$gf/onest/Onest[wght].ttf"
candidate "Mona Sans"       "OFL-1.1" "grotesque with personality"      "$gf/monasans/MonaSans[wdth,wght].ttf"
candidate "Instrument Sans" "OFL-1.1" "narrow and elegant"             "$gf/instrumentsans/InstrumentSans[wdth,wght].ttf"
candidate "Reddit Sans"     "OFL-1.1" "made for small text"       "$gf/redditsans/RedditSans[wght].ttf"
candidate "Nunito"          "OFL-1.1" "truly round"              "$gf/nunito/Nunito[wght].ttf"

{
    echo "["
    for i in "${!entries[@]}"; do
        if (( i < ${#entries[@]} - 1 )); then
            echo "${entries[$i]},"
        else
            echo "${entries[$i]}"
        fi
    done
    echo "]"
} > "$index.part"
mv "$index.part" "$index"

echo "${#entries[@]} candidates in $dest"
exit "$failed"
