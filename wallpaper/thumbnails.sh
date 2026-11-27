#!/usr/bin/env bash
# Lists what the wallpaper picker (wallpaper/WallpaperPicker.qml) has and makes
# sure each thing has its thumbnail in the cache. WallpaperPicker runs it in a
# separate process; it prints one line per entry, "path<TAB>thumbnail[<TAB>name]",
# first those already up to date and then each one as it is generated (with
# magick; without magick the thumbnail stays empty and the view loads the
# original shrunk).
#
#   thumbnails.sh <directory> <cache> <WIDTHxHEIGHT>
#
# What goes in:
#  - images (jpg, jpeg, png) in the directory root, no recursion.
#  - videos (mp4, webm, mkv, mov, m4v) in <directory>/videos. ffmpeg extracts a
#    frame (second 1; the first one if the video is shorter) to
#    <cache>/videos/<md5 of the video>.jpg. That frame is what is set as
#    wallpaper (the shell does not play video) and the name shown is the video's.
#    A "video-<name>.png" in the root (fondo-video's poster) is skipped if
#    videos/<name>.<ext> exists, so the video does not show up twice.
#
# The thumbnail is named after the md5 of the path (the same Qt.md5 gives in
# QML) and is redone if its source is newer.
set -u
dir=$1 cache=$2 size=$3
videos=$dir/videos
VIDEO_EXTS=(mp4 webm mkv mov m4v)
mkdir -p "$cache/videos"
shopt -s nullglob nocaseglob

key() { printf %s "$1" | md5sum | cut -c1-32; }

# Is there a video with that name (no extension) in videos/?
has_video() {
    local e
    for e in "${VIDEO_EXTS[@]}"; do
        [[ -f "$videos/$1.$e" ]] && return 0
    done
    return 1
}

# Does the thumbnail (2nd) exist and is it newer than its source (1st)?
is_fresh() {
    [[ -f $2 && ! $1 -nt $2 ]]
}

# Extracts the frame of $1 into $2. ffmpeg exits with code 0 without writing
# anything if the video is shorter than -ss (happens with short loops): that is
# why the file is checked and not the code.
frame() {
    local tmp="$2.tmp.jpg"
    ffmpeg -loglevel error -y -ss 1 -i "$1" -frames:v 1 -q:v 3 "$tmp" 2>/dev/null || true
    if [[ ! -s $tmp ]]; then
        ffmpeg -loglevel error -y -i "$1" -frames:v 1 -q:v 3 "$tmp" 2>/dev/null || true
    fi
    if [[ -s $tmp ]]; then mv -f "$tmp" "$2"; else rm -f "$tmp"; fi
    [[ -s $2 ]]
}

# Thumbnail of $1 into $2; prints only if it made it.
make_thumb() {
    command -v magick >/dev/null 2>&1 \
        && magick "$1[0]" -auto-orient -resize "${size}^" -gravity center -extent "$size" -quality 88 "$2" 2>/dev/null
}

pending=()   # images without an up-to-date thumbnail
vids=()      # videos without frame or up-to-date thumbnail

for f in "$dir"/*.jpg "$dir"/*.jpeg "$dir"/*.png; do
    b=${f##*/}
    if [[ ${b,,} == video-* ]]; then
        stem=${b:6}
        stem=${stem%.*}
        has_video "$stem" && continue
    fi
    t="$cache/$(key "$f").jpg"
    if is_fresh "$f" "$t"; then
        printf '%s\t%s\n' "$f" "$t"
    else
        pending+=("$f")
    fi
done

for e in "${VIDEO_EXTS[@]}"; do
    for v in "$videos"/*."$e"; do
        still="$cache/videos/$(key "$v").jpg"
        t="$cache/$(key "$still").jpg"
        if is_fresh "$v" "$still" && is_fresh "$still" "$t"; then
            printf '%s\t%s\t%s\n' "$still" "$t" "${v##*/}"
        else
            vids+=("$v")
        fi
    done
done

for f in "${pending[@]}"; do
    t="$cache/$(key "$f").jpg"
    if make_thumb "$f" "$t"; then
        printf '%s\t%s\n' "$f" "$t"
    else
        printf '%s\t\n' "$f"
    fi
done

for v in "${vids[@]}"; do
    still="$cache/videos/$(key "$v").jpg"
    is_fresh "$v" "$still" || frame "$v" "$still" || continue
    t="$cache/$(key "$still").jpg"
    if make_thumb "$still" "$t"; then
        printf '%s\t%s\t%s\n' "$still" "$t" "${v##*/}"
    else
        printf '%s\t\t%s\n' "$still" "${v##*/}"
    fi
done
