#!/usr/bin/env bash
# The external programs the shell calls: the only list. Used by install.sh
# (warns about the missing ones) and services/Dependencies (on startup, a
# notification with the missing ones), so an absent program does not make
# something fail silently (the laptop without imagemagick: the capture exited
# with 127).
#
#   ./dependencies.sh              the missing ones: "program<TAB>package<TAB>purpose", one per line; exits 1 if any is missing
#   ./dependencies.sh --all        the whole table, with the "kind" column
#   ./dependencies.sh --pacman     the command to install the missing ones (empty if none is missing)
#
# kind: "yes" = the shell uses it on any machine; "optional" = only on some
# (NVIDIA, MangoHud, headsets, notebook) and its piece tolerates it.
# A new program in the code goes here and its package in proyecto.toml.
set -u

# program | package | kind | purpose
table='
qs|quickshell|yes|the shell
hyprctl|hyprland|yes|windows, monitors, capture, workspaces
python3|python|yes|the scripts in services/ and wallpaper/
bash|bash|yes|the commands of the pieces
magick|imagemagick|yes|cropping captures, wallpaper and viewer thumbnails, SDDM theme
grim|grim|yes|freezing the screen for the capture
slurp|slurp|yes|fallback capture (~/.local/bin/captura)
wl-copy|wl-clipboard|yes|copying the capture, the color and search results
wl-paste|wl-clipboard|yes|clipboard history
cliphist|cliphist|yes|clipboard history
notify-send|libnotify|yes|notifications (capture, color, battery)
tesseract|tesseract tesseract-data-spa tesseract-data-eng|yes|reading text from the screen (capture text), in Spanish and English
ffmpeg|ffmpeg|yes|the still frame of video wallpapers
mpvpaper|mpvpaper|yes|playing video wallpapers
socat|socat|yes|pausing and resuming video wallpapers
setpriv|util-linux|yes|making mpvpaper die with the shell
lsblk|util-linux|yes|the Disks window
pactl|libpulse|yes|volume and audio outputs
wpctl|wireplumber|yes|volume and microphone
hyprpicker|hyprpicker|yes|color picker
gpu-screen-recorder|gpu-screen-recorder|yes|screen recording
curl|curl|yes|the lock screen weather
gio|glib2|yes|opening files from search and the viewer
xdg-open|xdg-utils|yes|opening the finished recording
busctl|systemd|yes|the tray
uwsm|uwsm|yes|launching apps and logging out
jq|jq|yes|SDDM theme
nice|coreutils|yes|cutting out the wallpaper subject without taking CPU from anything (wallpaper/Cutout)
fc-match|fontconfig|yes|the lock clock font, to measure how much the subject covers it
ssh|openssh|optional|the server disks in Disks
ping|iputils|optional|the gamer mode ping
nvidia-smi|nvidia-utils|optional|NVIDIA GPU readings in gamer mode
mangohud|mangohud|optional|gamer mode fps
headsetcontrol|headsetcontrol|optional|headset battery
qsb|qt6-shadertools|optional|recompiling a .frag
'

rows() {
    local line
    while IFS= read -r line; do
        [[ -n $line ]] && printf '%s\n' "$line"
    done <<<"$table"
}

missing() {
    local prog pkg kind purpose
    while IFS='|' read -r prog pkg kind purpose; do
        [[ $kind == yes ]] || continue
        command -v "$prog" >/dev/null 2>&1 || printf '%s\t%s\t%s\n' "$prog" "$pkg" "$purpose"
    done < <(rows)
}

case "${1:-}" in
--all|--todas) # lang-check: no
    printf 'program\tpackage\tkind\tpurpose\n'
    rows | tr '|' '\t'
    ;;
--pacman)
    pkgs="$(missing | cut -f2 | sort -u | tr '\n' ' ')"
    [[ -z ${pkgs// /} ]] || echo "sudo pacman -S --needed ${pkgs% }"
    ;;
"")
    out="$(missing)"
    [[ -z $out ]] && exit 0
    printf '%s\n' "$out"
    exit 1
    ;;
*)
    sed -n '8,10p' "$0" >&2
    exit 2
    ;;
esac
