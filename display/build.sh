#!/usr/bin/env bash
# Builds display/ctm (services/Display: night light and grayscale).
# The XML is from hyprwm/hyprland-protocols (protocols/hyprland-ctm-control-v1.xml).
# install.sh runs it; by hand: display/build.sh
set -euo pipefail
here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
tmp="$(mktemp -d)"
trap 'rm -r -- "$tmp"' EXIT
wayland-scanner client-header "$here/hyprland-ctm-control-v1.xml" "$tmp/hyprland-ctm-control-v1-client.h"
wayland-scanner private-code "$here/hyprland-ctm-control-v1.xml" "$tmp/hyprland-ctm-control-v1.c"
cc -O2 -Wall -Wextra -o "$here/ctm" -I"$tmp" "$here/ctm.c" "$tmp/hyprland-ctm-control-v1.c" $(pkg-config --cflags --libs wayland-client)
echo "display/ctm built"
