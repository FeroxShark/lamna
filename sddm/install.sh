#!/usr/bin/env bash
# Arma el tema de SDDM "ferox" (sddm/ferox/) en una carpeta de staging, con
# lo que el greeter no puede leer solo (corre como el usuario sddm, sin
# acceso a ~):
#
#   - fondo.jpg: el fondo actual del monitor principal (el mismo que muestra
#     el bloqueo, ~/.config/fondo/), ya desenfocado. Si es un video, un frame.
#   - avatar.png: ~/.face, ~/.face.icon o el de AccountsService.
#   - glass.frag.qsb: el shader del vidrio (vidrio/).
#   - theme.conf: el acento de ~/.config/shell/ajustes.json, los tokens de
#     theme/tokens.json y los resortes de motion/tokens.json.
#
# No usa sudo: al final imprime los comandos para instalarlo. Hay que
# volver a correrlo (y reinstalar) si cambia el fondo, el acento o el avatar.
#
#   sddm/instalar.sh            arma el staging e imprime los comandos
#   sddm/instalar.sh --probar   además abre el greeter en modo de prueba
#
# Variables:
#   SHELL_FONDO_CONFIG   carpeta de config del fondo (la misma que run.sh)
#   SHELL_AJUSTES        ajustes del shell (la misma que run.sh)
#   SDDM_STAGING         dónde armar el tema (~/.cache/shell/sddm/ferox)
#   SDDM_SALIDA          monitores del formulario, separados por coma (el
#                        fondo sale del primero); vacío = el primario.
#                        Se puede dejar en ~/.config/shell/entorno
set -euo pipefail

repo="$(dirname "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")"
source "$repo/env.sh"
cargar_entorno
fondo_dir="${SHELL_WALLPAPER_CONFIG:-${SHELL_FONDO_CONFIG:-$HOME/.config/fondo/}}" # lang-check: no
# lang-check: legacy-start
ajustes="${SHELL_SETTINGS:-${SHELL_AJUSTES:-}}"
if [[ -z "$ajustes" ]]; then
    cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/shell"
    if [[ -r "$cfg_dir/settings.json" ]]; then
        ajustes="$cfg_dir/settings.json"
    else
        ajustes="$cfg_dir/ajustes.json"
    fi
fi
# lang-check: legacy-end
staging="${SDDM_STAGING:-${XDG_CACHE_HOME:-$HOME/.cache}/shell/sddm/ferox}"
salidas="${SDDM_OUTPUT:-${SDDM_SALIDA:-}}" # lang-check: no
salida="${salidas%%,*}"
# El desenfoque del bloqueo (Theme.lockBlur × lockBlurMax, 48 px en
# MultiEffect) hecho una vez con ImageMagick, sobre la imagen a 1080p.
blur_sigma=24

for cmd in magick ffmpeg jq; do
    command -v "$cmd" >/dev/null || { echo "falta $cmd" >&2; exit 1; }
done

rm -rf "$staging"
mkdir -p "$staging"
cp "$repo"/sddm/ferox/{Main.qml,ThemeTokens.qml,Spring.qml,Glass.qml,Strings.js,metadata.desktop} "$staging"/
cp "$repo/glass/glass.frag.qsb" "$staging"/

# --- Fondo -----------------------------------------------------------------

wall=""
for f in ${salida:+"$fondo_dir/$salida"} "$fondo_dir/todos"; do
    if [[ -s "$f" ]]; then
        wall="$(head -n1 "$f")"
        break
    fi
done
fondo=""
if [[ -n "$wall" && -r "$wall" ]]; then
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    src="$wall"
    case "${wall,,}" in
        *.mp4 | *.webm | *.mkv | *.mov)
            ffmpeg -v error -y -ss 1 -i "$wall" -frames:v 1 "$tmp/frame.png" \
                || ffmpeg -v error -y -i "$wall" -frames:v 1 "$tmp/frame.png"
            src="$tmp/frame.png"
            ;;
        *) src="$wall[0]" ;;
    esac
    magick "$src" -resize 1920x1080^ -gravity center -extent 1920x1080 \
        -blur 0x"$blur_sigma" -quality 92 "$staging/fondo.jpg"
    fondo="fondo.jpg"
    echo "fondo: $wall"
else
    echo "fondo: no encontré la imagen en $fondo_dir (queda el tinte liso)" >&2
fi

# --- Avatar ----------------------------------------------------------------

avatar=""
for f in "$HOME/.face" "$HOME/.face.icon" "/var/lib/AccountsService/icons/$USER"; do
    if [[ -r "$f" ]]; then
        magick "$f[0]" -resize 256x256^ -gravity center -extent 256x256 "$staging/avatar.png"
        avatar="avatar.png"
        echo "avatar: $f"
        break
    fi
done
[[ -n "$avatar" ]] || echo "avatar: no hay, queda la inicial" >&2

# --- theme.conf ------------------------------------------------------------

acento="#d3d7de"
if [[ -r "$ajustes" ]]; then
    acento="$(jq -r '.accent // "#d3d7de"' "$ajustes")"
fi
theme="$repo/theme/tokens.json"
motion="$repo/motion/tokens.json"
t() { jq -r "$1" "$theme"; }
m() { jq -r "$1" "$motion"; }

{
    echo "# Generado por sddm/install.sh: no editar a mano."
    echo "[General]"
    echo "fondo=$fondo"
    echo "avatar=$avatar"
    echo "usuario=$USER"
    echo "sesion=hyprland-uwsm.desktop"
    echo "salidas=$salidas"
    echo "fuente=$(t '.font.family')"
    echo "acento=$acento"
    echo "materialRegular=$(t '.material.regular')"
    echo "materialThick=$(t '.material.thick')"
    echo "bordeArriba=$(t '.edge.top')"
    echo "bordeAbajo=$(t '.edge.bottom')"
    echo "sombra=$(t '.shadow')"
    echo "textoPrimario=$(t '.text.primary')"
    echo "textoSecundario=$(t '.text.secondary')"
    echo "apagado=$(t '.feedback.muted')"
    echo "hover=$(t '.feedback.hover')"
    echo "presion=$(t '.feedback.press')"
    for k in snappy smooth gentle bouncy; do
        echo "${k}Response=$(m ".$k.response")"
        echo "${k}Amortiguacion=$(m ".$k.dampingRatio")"
    done
} >"$staging/theme.conf"

chmod -R a+rX "$staging"
echo "tema armado en $staging"

# --probar abre una copia con `prueba=1`: los botones de apagado se ven
# aunque el greeter de prueba no los ofrezca, y no llaman a sddm. El staging
# (lo que se instala) queda sin eso.
if [[ "${1:-}" == "--test" || "${1:-}" == "--probar" ]]; then # lang-check: no
    prueba="$(mktemp -d)/ferox"
    cp -r "$staging" "$prueba"
    echo "prueba=1" >>"$prueba/theme.conf"
    exec sddm-greeter-qt6 --test-mode --theme "$prueba"
fi

cat <<EOF

Para instalarlo (copiá y pegá; piden la contraseña):

  sudo snapper -c root create -d "antes del tema ferox de SDDM"
  sudo rm -rf /usr/share/sddm/themes/ferox
  sudo cp -r "$staging" /usr/share/sddm/themes/ferox
  sudo chmod -R a+rX /usr/share/sddm/themes/ferox
  sudo mkdir -p /etc/sddm.conf.d
  printf '[Theme]\nCurrent=ferox\n' | sudo tee /etc/sddm.conf.d/10-tema.conf

Probarlo sin cerrar sesión: sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/ferox
Volver al de antes: sudo rm /etc/sddm.conf.d/10-tema.conf
EOF
