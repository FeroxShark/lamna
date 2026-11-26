#!/usr/bin/env bash
# Deja el shell instalado en la sesión según la receta de proyecto.toml: los
# enlaces y la unit de usuario. Se puede correr las veces
# que haga falta: lo que ya está bien no se toca.
#
#   ./instalar.sh            instala
#   ./instalar.sh --mirar    dice qué haría, sin tocar nada
#
# Lo que hace:
#   - ~/.config/systemd/user/shell.service, generada desde
#     systemd/shell.service.in con la ruta de este clon, y la habilita.
#     Si el clon se mueve o la plantilla cambia, hay que volver a correrlo. Si el shell no está corriendo lo arranca; si ya corre no lo
#     reinicia (una unit cambiada vale desde el próximo arranque, o con
#     `systemctl --user restart shell.service`).
#   - ~/.config/MangoHud/MangoHud.conf -> gamer/MangoHud.conf (los fps del
#     modo gamer, docs/modo-gamer.md).
#   - ~/.local/bin/shell-discos -> discos/shell-discos y
#     ~/.local/share/applications/shell-discos.desktop ->
#     discos/shell-discos.desktop: el comando y la entrada "Discos" del
#     lanzador (docs/discos.md).
#
#   - ~/.local/bin/visor -> visor/visor y
#     ~/.local/share/applications/visor-ferox.desktop: el visor de fotos y
#     videos (docs/visor.md). El predeterminado de cada tipo (xdg-mime) lo
#     eligió Ferox en ~/.config/mimeapps.list; no se toca acá.
#
#   - ~/.local/share/qs-glass -> glass/: el vidrio líquido como módulo
#     compartido (`import qs.glass`). Otra config de Quickshell lo usa con
#     un enlace `vidrio` en su raíz, al lado de su shell.qml:
#         ln -s ~/.local/share/qs-glass <config>/glass
#     (CLAUDE.md, "Módulo qs.vidrio").
#
# Lo que NO hace, porque pide sudo o es de Ferox:
#   - los paquetes (la lista está en proyecto.toml, y programa por programa en
#     dependencias.sh; avisa los que faltan con el comando para instalarlos);
#   - el tema de SDDM: sddm/instalar.sh lo arma e imprime los comandos;
#   - los atajos y las layerrules de ~/.config/hypr/hyprland.lua.
#
# Un archivo que no es el enlace esperado se guarda al lado como
# <nombre>.antes-de-instalar antes de reemplazarlo.
#
# Se comprueba con `proyectos-doctor shell`.
set -euo pipefail

repo="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
mirar=0
[[ "${1:-}" == "--dry-run" || "${1:-}" == "--mirar" ]] && mirar=1 # lang-check: no

# Desde un worktree los enlaces quedarían apuntando a una carpeta que se
# borra: solo se instala desde el tree principal.
if [[ "$(git -C "$repo" rev-parse --git-dir 2>/dev/null)" != "$(git -C "$repo" rev-parse --git-common-dir 2>/dev/null)" ]]; then
    echo "install.sh: $repo es un worktree; corrélo desde el tree principal del proyecto" >&2
    exit 1
fi

hacer() {
    if ((mirar)); then
        echo "  haría: $*"
    else
        "$@"
    fi
}

# enlazar <ruta> <destino>: deja <ruta> como symlink a <destino>.
enlazar() {
    local ruta="$1" destino="$2"
    if [[ ! -e "$destino" ]]; then
        echo "falta $destino" >&2
        exit 1
    fi
    if [[ -L "$ruta" && "$(readlink -f "$ruta")" == "$(readlink -f "$destino")" ]]; then
        echo "ok      $ruta"
        return
    fi
    echo "enlazo  $ruta -> $destino"
    hacer mkdir -p "$(dirname "$ruta")"
    if [[ -e "$ruta" || -L "$ruta" ]]; then
        hacer mv -f "$ruta" "$ruta.antes-de-instalar"
    fi
    hacer ln -s "$destino" "$ruta"
}

# generar_unit <ruta>: la unit con la ruta real del clon.
generar_unit() {
    local ruta="$1" contenido clon="${repo//%/%%}"
    contenido="$(<"$repo/systemd/shell.service.in")"
    contenido="${contenido//@REPO@/"$clon"}"
    if [[ -f "$ruta" && ! -L "$ruta" && "$(<"$ruta")" == "$contenido" ]]; then
        echo "ok      $ruta"
        return
    fi
    echo "genero  $ruta"
    ((mirar)) && return
    mkdir -p "$(dirname "$ruta")"
    if [[ -e "$ruta" || -L "$ruta" ]]; then
        mv -f "$ruta" "$ruta.antes-de-instalar"
    fi
    printf '%s\n' "$contenido" >"$ruta"
}

generar_unit "$HOME/.config/systemd/user/shell.service"
enlazar "$HOME/.config/MangoHud/MangoHud.conf" "$repo/gamer/MangoHud.conf"
enlazar "$HOME/.local/bin/shell-disks" "$repo/disks/shell-disks"
enlazar "$HOME/.local/bin/shell-discos" "$repo/disks/shell-disks" # lang-check: no
enlazar "$HOME/.local/share/applications/shell-disks.desktop" "$repo/disks/shell-disks.desktop"
# lang-check: legacy-start
if [[ -L "$HOME/.local/share/applications/shell-discos.desktop" ]]; then
    echo "saco    $HOME/.local/share/applications/shell-discos.desktop"
    hacer rm "$HOME/.local/share/applications/shell-discos.desktop"
fi
# lang-check: legacy-end
enlazar "$HOME/.local/bin/viewer" "$repo/viewer/viewer"
enlazar "$HOME/.local/bin/visor" "$repo/viewer/viewer" # lang-check: no
enlazar "$HOME/.local/share/qs-glass" "$repo/glass"
enlazar "$HOME/.local/share/applications/visor-ferox.desktop" "$repo/viewer/visor-ferox.desktop"

# pantalla/ctm (luz nocturna y grises): compilado, fuera de git.
if [[ ! -x "$repo/display/ctm" || "$repo/display/ctm.c" -nt "$repo/display/ctm" ]]; then
    hacer "$repo/display/build.sh"
else
    echo "ok      display/ctm compilado"
fi

hacer systemctl --user daemon-reload
if [[ "$(systemctl --user is-enabled shell.service 2>/dev/null)" == enabled ]]; then
    echo "ok      shell.service habilitada"
else
    echo "habilito shell.service"
    hacer systemctl --user enable shell.service
fi
if systemctl --user is-active --quiet shell.service; then
    echo "ok      shell.service corriendo (no se reinicia)"
elif [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    echo "arranco shell.service"
    hacer systemctl --user start shell.service
else
    echo "shell.service arranca al entrar a Hyprland"
fi

# Los paquetes de la receta: solo avisa.
if command -v pacman >/dev/null && command -v python3 >/dev/null; then
    faltan="$(python3 - "$repo/proyecto.toml" <<'EOF' | xargs -r pacman -Q 2>&1 >/dev/null | sed -n "s/.*'\(.*\)' was not found.*/\1/p" | tr '\n' ' '
import sys, tomllib
r = tomllib.load(open(sys.argv[1], "rb")).get("instalar", {})
print("\n".join(r.get("paquetes", []) + r.get("aur", [])))
EOF
)"
    [[ -z "$faltan" ]] || echo "faltan paquetes: sudo pacman -S --needed $faltan" >&2
fi
# Y programa por programa (dependencias.sh, la lista que revisa el shell al
# arrancar): sirve también donde no hay pacman o el paquete se llama distinto.
if ! progs="$("$repo/dependencies.sh")"; then
    echo "faltan programas que llama el shell (programa, paquete, para qué):" >&2
    printf '%s\n' "$progs" | sed 's/^/  /' >&2
    "$repo/dependencies.sh" --pacman >&2
else
    echo "ok      programas que llama el shell (dependencies.sh)"
fi

if [[ ! -e /usr/share/sddm/themes/ferox/Main.qml ]]; then
    echo "falta el tema de SDDM: corré sddm/install.sh y pegá los comandos que imprime" >&2
fi

echo "listo. Comprobalo con: proyectos-doctor shell"
