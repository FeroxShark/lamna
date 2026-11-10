#!/usr/bin/env bash
# Compila pantalla/ctm (services/Pantalla: luz nocturna y escala de grises).
# El XML es de hyprwm/hyprland-protocols (protocols/hyprland-ctm-control-v1.xml).
# Lo corre instalar.sh; a mano: pantalla/construir.sh
set -euo pipefail
aqui="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
tmp="$(mktemp -d)"
trap 'rm -r -- "$tmp"' EXIT
wayland-scanner client-header "$aqui/hyprland-ctm-control-v1.xml" "$tmp/hyprland-ctm-control-v1-client.h"
wayland-scanner private-code "$aqui/hyprland-ctm-control-v1.xml" "$tmp/hyprland-ctm-control-v1.c"
cc -O2 -Wall -Wextra -o "$aqui/ctm" -I"$tmp" "$aqui/ctm.c" "$tmp/hyprland-ctm-control-v1.c" $(pkg-config --cflags --libs wayland-client)
echo "pantalla/ctm listo"
