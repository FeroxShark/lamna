#!/usr/bin/env bash
# Los programas de afuera que llama el shell: la única lista. La usan
# instalar.sh (avisa los que faltan) y services/Dependencias (al arrancar,
# una notificación con los que faltan), así un programa ausente no hace
# fallar algo callado (la laptop sin imagemagick: la captura salía con 127).
#
#   ./dependencias.sh              los que faltan: "programa<TAB>paquete<TAB>para", uno por línea; sale 1 si falta alguno
#   ./dependencias.sh --todas      la tabla entera, con la columna "tipo"
#   ./dependencias.sh --pacman     el comando para instalar los que faltan (vacío si no falta nada)
#
# tipo: "si" = lo usa el shell en cualquier máquina; "opcional" = solo en
# algunas (NVIDIA, MangoHud, auriculares, notebook) y su pieza lo tolera.
# Un programa nuevo en el código va acá y su paquete en proyecto.toml.
set -u

# programa | paquete | tipo | para
tabla='
qs|quickshell|si|el shell
hyprctl|hyprland|si|ventanas, monitores, captura, workspaces
python3|python|si|los scripts de services/ y fondo/
bash|bash|si|los comandos de las piezas
magick|imagemagick|si|recortar la captura, miniaturas de fondos y del visor, tema de SDDM
grim|grim|si|congelar la pantalla para la captura
slurp|slurp|si|captura de respaldo (~/.local/bin/captura)
wl-copy|wl-clipboard|si|copiar la captura, el color y lo del buscador
wl-paste|wl-clipboard|si|historial del portapapeles
cliphist|cliphist|si|historial del portapapeles
notify-send|libnotify|si|avisos (captura, color, batería)
tesseract|tesseract tesseract-data-spa tesseract-data-eng|si|leer el texto de la pantalla (captura texto), en español e inglés
ffmpeg|ffmpeg|si|el cuadro de los videos de fondo
mpvpaper|mpvpaper|si|reproducir los videos de fondo
socat|socat|si|pausar y seguir los videos de fondo
setpriv|util-linux|si|que mpvpaper muera con el shell
lsblk|util-linux|si|la ventana Discos
pactl|libpulse|si|volumen y salidas de audio
wpctl|wireplumber|si|volumen y micrófono
hyprpicker|hyprpicker|si|selector de color
gpu-screen-recorder|gpu-screen-recorder|si|grabación de pantalla
curl|curl|si|el clima del bloqueo
gio|glib2|si|abrir archivos del buscador y del visor
xdg-open|xdg-utils|si|abrir la grabación terminada
busctl|systemd|si|la bandeja
uwsm|uwsm|si|lanzar apps y cerrar sesión
jq|jq|si|tema de SDDM
nice|coreutils|si|recortar el personaje del fondo sin quitarle CPU a nada (fondo/Recorte)
fc-match|fontconfig|si|la fuente del reloj del bloqueo, para medir cuánto lo tapa el personaje
ssh|openssh|opcional|los discos del servidor en Discos
ping|iputils|opcional|el ping del modo gamer
nvidia-smi|nvidia-utils|opcional|los datos de la GPU NVIDIA en el modo gamer
mangohud|mangohud|opcional|los fps del modo gamer
headsetcontrol|headsetcontrol|opcional|la batería de los auriculares
qsb|qt6-shadertools|opcional|recompilar un .frag
'

filas() {
    local linea
    while IFS= read -r linea; do
        [[ -n $linea ]] && printf '%s\n' "$linea"
    done <<<"$tabla"
}

faltan() {
    local prog paq tipo para
    while IFS='|' read -r prog paq tipo para; do
        [[ $tipo == si ]] || continue
        command -v "$prog" >/dev/null 2>&1 || printf '%s\t%s\t%s\n' "$prog" "$paq" "$para"
    done < <(filas)
}

case "${1:-}" in
--all|--todas) # lang-check: no
    printf 'programa\tpaquete\ttipo\tpara\n'
    filas | tr '|' '\t'
    ;;
--pacman)
    paqs="$(faltan | cut -f2 | sort -u | tr '\n' ' ')"
    [[ -z ${paqs// /} ]] || echo "sudo pacman -S --needed ${paqs% }"
    ;;
"")
    out="$(faltan)"
    [[ -z $out ]] && exit 0
    printf '%s\n' "$out"
    exit 1
    ;;
*)
    sed -n '8,10p' "$0" >&2
    exit 2
    ;;
esac
