#!/usr/bin/env bash
# Leaves the shell installed in the session following the proyecto.toml recipe:
# the links and the user unit. It can be run as many times as needed: what is
# already right is not touched.
#
#   ./install.sh              installs
#   ./install.sh --dry-run    says what it would do, without touching anything
#
# What it does:
#   - ~/.config/systemd/user/shell.service, generated from
#     systemd/shell.service.in with the path of this clone, and enables it.
#     If the clone moves or the template changes, run it again. If the shell is
#     not running it starts it; if it is already running it does not restart it
#     (a changed unit applies from the next start, or with
#     `systemctl --user restart shell.service`).
#   - ~/.config/MangoHud/MangoHud.conf -> gamer/MangoHud.conf (the gamer mode
#     fps, docs/modo-gamer.md).
#   - ~/.local/bin/shell-disks -> disks/shell-disks (plus the old name
#     shell-discos) and ~/.local/share/applications/shell-disks.desktop ->
#     disks/shell-disks.desktop: the command and the "Disks" entry of the
#     launcher (docs/discos.md).
#
#   - ~/.local/bin/viewer -> viewer/viewer (plus the old name visor) and
#     ~/.local/share/applications/visor-ferox.desktop: the photo and video
#     viewer (docs/visor.md). The default for each type (xdg-mime) was chosen
#     by Ferox in ~/.config/mimeapps.list; it is not touched here.
#
#   - ~/.local/share/qs-glass -> glass/: the liquid glass as a shared module
#     (`import qs.glass`). Another Quickshell config uses it with a `glass`
#     link in its root, next to its shell.qml:
#         ln -s ~/.local/share/qs-glass <config>/glass
#     (see CLAUDE.md).
#
# What it does NOT do, because it needs sudo or is Ferox's call:
#   - the packages (the list is in proyecto.toml, and program by program in
#     dependencies.sh; it warns about the missing ones with the install command);
#   - the SDDM theme: sddm/install.sh builds it and prints the commands;
#   - the binds and layerrules of ~/.config/hypr/hyprland.lua.
#
# A file that is not the expected link is kept next to it as
# <name>.antes-de-instalar before replacing it.
#
# Check with `proyectos-doctor shell`.
set -euo pipefail

repo="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
dry_run=0
[[ "${1:-}" == "--dry-run" || "${1:-}" == "--mirar" ]] && dry_run=1 # lang-check: no

# From a worktree the links would point at a folder that gets deleted: only
# install from the main tree.
if [[ "$(git -C "$repo" rev-parse --git-dir 2>/dev/null)" != "$(git -C "$repo" rev-parse --git-common-dir 2>/dev/null)" ]]; then
    echo "install.sh: $repo is a worktree; run it from the main tree of the project" >&2
    exit 1
fi

run() {
    if ((dry_run)); then
        echo "  would: $*"
    else
        "$@"
    fi
}

# link <path> <target>: leaves <path> as a symlink to <target>.
link() {
    local link_path="$1" target="$2"
    if [[ ! -e "$target" ]]; then
        echo "missing $target" >&2
        exit 1
    fi
    if [[ -L "$link_path" && "$(readlink -f "$link_path")" == "$(readlink -f "$target")" ]]; then
        echo "ok      $link_path"
        return
    fi
    echo "link    $link_path -> $target"
    run mkdir -p "$(dirname "$link_path")"
    if [[ -e "$link_path" || -L "$link_path" ]]; then
        run mv -f "$link_path" "$link_path.antes-de-instalar"
    fi
    run ln -s "$target" "$link_path"
}

# generate_unit <path>: the unit with the real path of the clone.
generate_unit() {
    local unit_path="$1" content clone="${repo//%/%%}"
    content="$(<"$repo/systemd/shell.service.in")"
    content="${content//@REPO@/"$clone"}"
    if [[ -f "$unit_path" && ! -L "$unit_path" && "$(<"$unit_path")" == "$content" ]]; then
        echo "ok      $unit_path"
        return
    fi
    echo "write   $unit_path"
    ((dry_run)) && return
    mkdir -p "$(dirname "$unit_path")"
    if [[ -e "$unit_path" || -L "$unit_path" ]]; then
        mv -f "$unit_path" "$unit_path.antes-de-instalar"
    fi
    printf '%s\n' "$content" >"$unit_path"
}

generate_unit "$HOME/.config/systemd/user/shell.service"
link "$HOME/.config/MangoHud/MangoHud.conf" "$repo/gamer/MangoHud.conf"
link "$HOME/.local/bin/shell-disks" "$repo/disks/shell-disks"
link "$HOME/.local/bin/shell-discos" "$repo/disks/shell-disks" # lang-check: no
link "$HOME/.local/share/applications/shell-disks.desktop" "$repo/disks/shell-disks.desktop"
# lang-check: legacy-start
if [[ -L "$HOME/.local/share/applications/shell-discos.desktop" ]]; then
    echo "remove  $HOME/.local/share/applications/shell-discos.desktop"
    run rm "$HOME/.local/share/applications/shell-discos.desktop"
fi
# lang-check: legacy-end
link "$HOME/.local/bin/viewer" "$repo/viewer/viewer"
link "$HOME/.local/bin/visor" "$repo/viewer/viewer" # lang-check: no
link "$HOME/.local/share/qs-glass" "$repo/glass"
link "$HOME/.local/share/applications/visor-ferox.desktop" "$repo/viewer/visor-ferox.desktop"

# display/ctm (night light and grayscale): compiled, outside git.
if [[ ! -x "$repo/display/ctm" || "$repo/display/ctm.c" -nt "$repo/display/ctm" ]]; then
    run "$repo/display/build.sh"
else
    echo "ok      display/ctm built"
fi

run systemctl --user daemon-reload
if [[ "$(systemctl --user is-enabled shell.service 2>/dev/null)" == enabled ]]; then
    echo "ok      shell.service enabled"
else
    echo "enable  shell.service"
    run systemctl --user enable shell.service
fi
if systemctl --user is-active --quiet shell.service; then
    echo "ok      shell.service running (not restarted)"
elif [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    echo "start   shell.service"
    run systemctl --user start shell.service
else
    echo "shell.service starts when entering Hyprland"
fi

# The recipe packages: it only warns.
if command -v pacman >/dev/null && command -v python3 >/dev/null; then
    missing="$(python3 - "$repo/proyecto.toml" <<'EOF' | xargs -r pacman -Q 2>&1 >/dev/null | sed -n "s/.*'\(.*\)' was not found.*/\1/p" | tr '\n' ' '
import sys, tomllib
r = tomllib.load(open(sys.argv[1], "rb")).get("instalar", {})
print("\n".join(r.get("paquetes", []) + r.get("aur", [])))
EOF
)"
    [[ -z "$missing" ]] || echo "missing packages: sudo pacman -S --needed $missing" >&2
fi
# And program by program (dependencies.sh, the list the shell checks on
# startup): also works where there is no pacman or the package has another name.
if ! progs="$("$repo/dependencies.sh")"; then
    echo "missing programs the shell calls (program, package, purpose):" >&2
    printf '%s\n' "$progs" | sed 's/^/  /' >&2
    "$repo/dependencies.sh" --pacman >&2
else
    echo "ok      programs the shell calls (dependencies.sh)"
fi

if [[ ! -e /usr/share/sddm/themes/ferox/Main.qml ]]; then
    echo "the SDDM theme is missing: run sddm/install.sh and paste the commands it prints" >&2
fi

echo "done. Check it with: proyectos-doctor shell"
