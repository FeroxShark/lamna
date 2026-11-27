#!/usr/bin/env bash
# Starts the shell. This is the ONLY place where its environment variables are
# defined and documented (SMOOTHNESS §7). The session-wide NVIDIA ones live in
# ~/.config/uwsm/env and are not touched from here.
#
#   ./run.sh                          launches the shell
#   ./run.sh ipc call debug overlay   talks to the shell already running
#   ./run.sh checklist                runs the SMOOTHNESS §11 checklist
#                                     against the shell already running
#
# Any variable below can be overridden when invoking it:
#   SHELL_DEBUG_OVERLAY=1 QSG_INFO=1 ./run.sh
set -euo pipefail

repo="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
source "$repo/env.sh"

# Qt Quick render loop. With the NVIDIA proprietary driver Qt picks `basic` on
# its own, which renders on the UI thread; `threaded` moves it to a separate
# thread and keeps the Animators smooth even if the UI stalls (SMOOTHNESS §3.3).
# Verify with QSG_INFO=1: it must say "threaded render loop".
export QSG_RENDER_LOOP="${QSG_RENDER_LOOP:-threaded}"

# Shell icon theme (Quickshell reads it). The Hyprland session has no Qt
# platform theme, so without this the shell stays on hicolor, which has each
# app's own icons but not the freedesktop standard names (dialog-password,
# network-wired, accessories-text-editor...): 22 of 82 apps had no icon in the
# launcher (2026-10-12). By default, the theme Ferox already chose for GTK (the
# same one services/icons.py reads); that theme inherits from hicolor, so
# nothing is lost.
if [[ -z "${QS_ICON_THEME:-}" ]]; then
    QS_ICON_THEME="$(sed -n 's/^gtk-icon-theme-name *= *//p' "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini" 2>/dev/null | head -n 1 || true)"
fi
if [[ -n "$QS_ICON_THEME" ]]; then
    export QS_ICON_THEME
fi

# Each user's own settings: ~/.config/shell/env (env.sh, examples/env). What
# comes in the environment wins. SHELL_MAIN_OUTPUT is handled separately, below:
# what was chosen in Settings goes first.
env_output="${SHELL_MAIN_OUTPUT:-}"
load_env
file_output="${SHELL_MAIN_OUTPUT:-}"
SHELL_MAIN_OUTPUT="$env_output"

# Output where the shell lives (CLAUDE.md §3). Without a value, the one chosen
# in Settings (`mainOutput` in settings.json); if none, the one from
# ~/.config/shell/env, and if neither, empty = the first output. It has to match
# the chosen one: on a hot reload the new generation starts with this one until
# it reads settings.json, and moving a reused window to another monitor makes
# Quickshell 0.3.2 crash in QWindow::setScreen (2026-11-15). If Ferox changes
# the main monitor in Settings, a hot reload will crash it once until the next
# shell restart.
if [[ -z "${SHELL_MAIN_OUTPUT:-}" ]]; then
    # lang-check: legacy-start
    settings_file="${SHELL_SETTINGS:-${SHELL_AJUSTES:-}}"
    if [[ -z "$settings_file" ]]; then
        cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/shell"
        if [[ -r "$cfg_dir/settings.json" ]]; then
            settings_file="$cfg_dir/settings.json"
        else
            settings_file="$cfg_dir/ajustes.json"
        fi
    fi
# 1 = start with the debug overlay visible.
    SHELL_MAIN_OUTPUT="$(sed -n 's/.*"mainOutput": *"\([^"]*\)".*/\1/p' "$settings_file" 2>/dev/null | head -n 1 || true)"
fi
export SHELL_MAIN_OUTPUT="${SHELL_MAIN_OUTPUT:-$file_output}"

# 1 = show the primitives test scene (debug/PrimitivesDemo.qml).
export SHELL_DEBUG_OVERLAY="${SHELL_DEBUG_OVERLAY:-0}"

# 1 = start with the motion lab open (debug/MotionLab.qml).
export SHELL_DEMO="${SHELL_DEMO:-0}"

# 1 = start with the font tester open (debug/FontLab.qml).
export SHELL_LAB="${SHELL_LAB:-0}"

# Mockup of the always-visible element to show (bar/, Phase 3):
export SHELL_FONTS="${SHELL_FONTS:-0}"

# a, b or c. Empty = none; it can be picked later with
# `./run.sh ipc call mockup set a|b|c|off`.
export SHELL_BAR_VARIANT="${SHELL_BAR_VARIANT:-${SHELL_MAQUETA:-}}" # lang-check: no

# 0 = the mockup does not reserve its strip (windows do not move). To try it
# without moving the desktop windows.
export SHELL_BAR_RESERVE="${SHELL_BAR_RESERVE:-${SHELL_MAQUETA_RESERVE:-1}}" # lang-check: no

# Pill shape (bar/Bar.qml): split (three pills with air between them, variant A
# chosen by Ferox on 2026-11-19; default) or single (the old pill). Live:
# `./run.sh ipc call bar shape split|single`.
export SHELL_PILL="${SHELL_PILL:-${SHELL_PASTILLA:-split}}" # lang-check: no

# 1 = the split pill with fixed fake data (rain 21°, batteries, 3
# notifications): ONLY for screenshots, never on the real shell.
export SHELL_PILL_DEMO="${SHELL_PILL_DEMO:-${SHELL_PASTILLA_DEMO:-0}}" # lang-check: no

# How the main monitor's pill coexists with windows (bar/Bar.qml): floating (no
# reservation, collapses if a window crosses it) or notch (stuck to the top,
# reserves its height + 1 px). Changed live with
# `./run.sh ipc call bar mode floating|notch`.
export SHELL_BAR_MODE="${SHELL_BAR_MODE:-${SHELL_BARRA:-floating}}" # lang-check: no

# In floating mode, what is left of the main pill when a window crosses it: line
# (the pill glass turned into a line) or compact (a small pill with the
# workspaces, the time and the short date). The side ones do not collapse:
# always the pill, reserving its strip. Both expand on hover. Changed live with
# `./run.sh ipc call bar collapse line|compact`.
export SHELL_BAR_COLLAPSE="${SHELL_BAR_COLLAPSE:-${SHELL_BARRA_REPLIEGUE:-line}}" # lang-check: no

# Liquid glass of Surface (docs/vidrio-liquido.md): empty = refracts the
# wallpaper where there is no window underneath; 0 = off (the usual glass, with
# the edge shine); `force` = refracts even with a window underneath (only for
# screenshots).
export SHELL_LIQUID="${SHELL_LIQUID:-${SHELL_LIQUIDO:-}}" # lang-check: no

# 1 = the power menu (power/) runs nothing: it logs the command (systemctl
# poweroff, systemctl reboot, uwsm stop) and carries on. For testing in a
# separate instance without turning off the machine. Changed live with
# `./run.sh ipc call power dry`.
export SHELL_POWER_DRY="${SHELL_POWER_DRY:-0}"

# N > 0 = instead of the real peripherals (UPower, headsetcontrol), the
# "battery" piece of the pill shows N fake devices of different types and
# levels, and no low battery warnings are sent: only for testing it
# (services/Battery.qml).
export SHELL_FAKE_BATTERY="${SHELL_FAKE_BATTERY:-${SHELL_BATERIA_FALSA:-0}}" # lang-check: no

# The live captions button of the pill (services/Captions.qml) runs
# SHELL_CAPTIONS_TOGGLE (by default ~/.local/bin/subtitulos-toggle.sh, the
# Alt+T one) and watches the user unit SHELL_CAPTIONS_UNIT (by default
# subtitulos.service). Without the script the button does not show. A test
# instance points both at a fake script and unit so as not to turn on the real
# captions.
export SHELL_CAPTIONS_TOGGLE="${SHELL_CAPTIONS_TOGGLE:-${SHELL_SUBTITULOS_TOGGLE:-}}" # lang-check: no
export SHELL_CAPTIONS_UNIT="${SHELL_CAPTIONS_UNIT:-${SHELL_SUBTITULOS_UNIT:-}}" # lang-check: no

# 0 = does not register the Hyprland global shortcuts (hl.dsp.global, appid
# `shell`: `shell:asomar`, holding Super peeks the bars). An appid:name can be
# registered by a single client and the second one is a protocol error that
# disconnects it: the test instance runs with SHELL_GLOBAL_SHORTCUTS=0 (the
# shortcut is tested with `./run.sh ipc call bar peek true|false`).
export SHELL_GLOBAL_SHORTCUTS="${SHELL_GLOBAL_SHORTCUTS:-${SHELL_ATAJOS:-1}}" # lang-check: no

# 1 = the shell draws the wallpaper (wallpaper/WallpaperWindow: one background
# layer per monitor, namespace fondo-shell, with a transition on change). It
# reads and writes ~/.config/fondo/<output|todos> like fondo-poner. While
# fondo.service (the stopgap wallpaper) is running it has to stay at 0: the two
# layers would cover each other. The picker (ipc call wallpapers toggle) works
# anyway, but the live preview only exists with the shell's wallpaper.
export SHELL_WALLPAPER="${SHELL_WALLPAPER:-${SHELL_FONDO:-0}}" # lang-check: no

# 0 = video wallpapers (.mp4 set with `fondo poner` or the picker) stay as a
# still frame; by default, with SHELL_WALLPAPER=1, they move with mpvpaper
# (wallpaper/WallpaperVideo). SHELL_MPVPAPER changes the binary (for a test).
export SHELL_WALLPAPER_VIDEO="${SHELL_WALLPAPER_VIDEO:-${SHELL_FONDO_VIDEO:-1}}" # lang-check: no
export SHELL_MPVPAPER="${SHELL_MPVPAPER:-mpvpaper}"
# Hardware decoding of the wallpaper videos (mpv hwdec). nvdec with the NVIDIA
# driver (the PC: auto picks nvidia-vaapi and mpvpaper aborts); vaapi on other
# GPUs (the laptop, AMD: with nvdec it decoded on the CPU, ~190% for a 4K h264,
# Ferox 2026-11-15).
SHELL_WALLPAPER_HWDEC="${SHELL_WALLPAPER_HWDEC:-${SHELL_FONDO_HWDEC:-}}" # lang-check: no
if [[ -z "$SHELL_WALLPAPER_HWDEC" ]]; then
    if [[ -d /proc/driver/nvidia ]]; then SHELL_WALLPAPER_HWDEC=nvdec; else SHELL_WALLPAPER_HWDEC=vaapi; fi
fi
export SHELL_WALLPAPER_HWDEC

# Where the picker takes its images from (jpg, jpeg, png; not recursive).
export SHELL_WALLPAPERS_DIR="${SHELL_WALLPAPERS_DIR:-${SHELL_FONDOS_DIR:-$HOME/Pictures/Wallpapers}}" # lang-check: no

# Wallpaper config directory (~/.config/fondo/<output|todos>). Empty = the usual
# one. A test instance points it elsewhere so as not to overwrite Ferox's
# wallpaper: SHELL_WALLPAPER_CONFIG=/tmp/fondo-prueba/ (with the slash).
export SHELL_WALLPAPER_CONFIG="${SHELL_WALLPAPER_CONFIG:-${SHELL_FONDO_CONFIG:-}}" # lang-check: no

# The node.name of the output this instance takes as the default one (the pill
# volume, the scroll wheel, the volume warning), without touching the system's.
# Empty = the real one. Only for testing in a separate instance on a null sink:
# SHELL_AUDIO_SINK=prueba_shell (see docs/aviso-volumen.md). It does not change
# where audio goes nor what `audio choose` does.
export SHELL_AUDIO_SINK="${SHELL_AUDIO_SINK:-}"
# The same for the microphone (the microphone mute warning): a null source,
# SHELL_AUDIO_SOURCE=prueba_mic (see docs/aviso-volumen.md). It does not change
# the default microphone.
export SHELL_AUDIO_SOURCE="${SHELL_AUDIO_SOURCE:-}"

# 1 = screen recording (recording/) also records system audio (the default
# output); 0 = video only. Changed live with `./run.sh ipc call recording audio`
# (applies from the next recording).
export SHELL_RECORDING_AUDIO="${SHELL_RECORDING_AUDIO:-${SHELL_GRABACION_AUDIO:-1}}" # lang-check: no

# 0 = no notification server (notifs/): it does not take
# org.freedesktop.Notifications on the bus. Only one process can own the name: a
# test instance runs with SHELL_NOTIFS=0 while Ferox's shell has it (otherwise
# it asks for it anyway and does not get it).
export SHELL_NOTIFS="${SHELL_NOTIFS:-1}"

# Notification history file (notifs/Notifs.qml): survives a shell restart. A
# test instance points it at /tmp so as not to overwrite Ferox's.
export SHELL_NOTIFS_HISTORY="${SHELL_NOTIFS_HISTORY:-${SHELL_NOTIFS_HISTORIAL:-}}" # lang-check: no

# Lock screen (lock/), only for a test instance. Never on Ferox's shell:
#   SHELL_LOCK_TEST=N   unlocks itself N seconds after locking, and enables
#                `ipc call lock attempt|type|esc|enter` with the lock held.
#                0 = never (the usual).
#   SHELL_LOCK_PAM=DIR  folder with another PAM `lock` file (for example one
#                with pam_permit, to test unlocking without the password).
#                Empty = lock/pam from the repo.
export SHELL_LOCK_TEST="${SHELL_LOCK_TEST:-${SHELL_BLOQUEO_PRUEBA:-0}}" # lang-check: no
export SHELL_LOCK_PAM="${SHELL_LOCK_PAM:-${SHELL_BLOQUEO_PAM:-}}" # lang-check: no

# Autolock (lock/): minutes without activity until it locks by itself (Ferox's
# decision, 2026-10-07). Chosen in Settings (Behavior, 30 to start with);
# SHELL_AUTOLOCK_MIN=N, if present, overrides it. 0 = off. It honors idle
# inhibitors (fullscreen with idle_inhibit, video) and never suspends nor turns
# off screens. Paused live with `./run.sh ipc call lock autolock false` (true
# resumes it).
#   SHELL_AUTOLOCK_SEC=N   only for a test instance: N seconds, overrides
#                SHELL_AUTOLOCK_MIN. Always with SHELL_LOCK_TEST.
#   A test instance (SHELL_GLOBAL_SHORTCUTS=0 or SHELL_POWER_DRY=1) starts with
#   autolock off unless SHELL_AUTOLOCK_MIN is passed: otherwise it locks
#   Ferox's real session on inactivity. The real one (shell.service) leaves it
#   empty: Settings is in charge.
if [ "$SHELL_GLOBAL_SHORTCUTS" = 0 ] || [ "$SHELL_POWER_DRY" = 1 ]; then
    export SHELL_AUTOLOCK_MIN="${SHELL_AUTOLOCK_MIN:-0}"
else
    export SHELL_AUTOLOCK_MIN="${SHELL_AUTOLOCK_MIN:-}"
fi
export SHELL_AUTOLOCK_SEC="${SHELL_AUTOLOCK_SEC:-${SHELL_AUTOLOCK_SEG:-0}}" # lang-check: no

# Screen off on idle (services/Idle, Settings → Screen and power; Ferox
# 2026-11-15). With presence (~/.config/presencia/config, the PC) its away mode
# does it and the shell turns nothing off; without presence (the notebook) the
# shell does dpms off after the chosen minutes and dims first.
#   SHELL_IDLE=own|away   overrides detection (empty = detect).
#   SHELL_IDLE_SEC=N   only for a test instance: N seconds instead of the
#                minutes from Settings.
#   SHELL_IDLE_DRY=1   logs the dpms instead of running it. A test instance
#   (SHELL_GLOBAL_SHORTCUTS=0 or SHELL_POWER_DRY=1) starts like that unless
#   SHELL_IDLE_DRY=0 is passed: otherwise it would turn off Ferox's screens.
export SHELL_IDLE="${SHELL_IDLE:-${SHELL_REPOSO:-}}" # lang-check: no
export SHELL_IDLE_SEC="${SHELL_IDLE_SEC:-${SHELL_REPOSO_SEG:-0}}" # lang-check: no
if [ "$SHELL_GLOBAL_SHORTCUTS" = 0 ] || [ "$SHELL_POWER_DRY" = 1 ]; then
    export SHELL_IDLE_DRY="${SHELL_IDLE_DRY:-${SHELL_REPOSO_DRY:-1}}" # lang-check: no
else
    export SHELL_IDLE_DRY="${SHELL_IDLE_DRY:-${SHELL_REPOSO_DRY:-0}}" # lang-check: no
fi

# The lock screen weather (services/Weather, Open-Meteo, no account):
#   SHELL_WEATHER="lat,lon"   from where (empty = no weather: it is neither
#                requested nor shown). Set it in ~/.config/shell/env.
export SHELL_WEATHER="${SHELL_WEATHER:-${SHELL_CLIMA:-}}" # lang-check: no

# File with the Settings choices (settings/, Super+I): the accent and what shows
# in the pill (services/Settings). Empty = ~/.config/shell/settings.json. A test
# instance points it at /tmp so as not to overwrite what Ferox chose.
export SHELL_SETTINGS="${SHELL_SETTINGS:-${SHELL_AJUSTES:-}}" # lang-check: no

# Config file of the presencia project, of which Settings (Behavior → Away mode)
# changes only "ausente_min" (services/Presence). Empty =
# ~/.config/presencia/config. A test instance points it at /tmp so as not to
# overwrite Ferox's.
export SHELL_PRESENCE_CONFIG="${SHELL_PRESENCE_CONFIG:-${SHELL_PRESENCIA_CONFIG:-}}" # lang-check: no

# Folder for the pinned clipboard entries (clipboard/): one file per pin plus
# the pins.json index. Empty = ~/.local/share/shell/clipboard. A test instance
# points it at /tmp so as not to touch Ferox's pins.
export SHELL_CLIPBOARD_PINS="${SHELL_CLIPBOARD_PINS:-${SHELL_PORTAPAPELES_FIJADAS:-}}" # lang-check: no

# Pill gamer mode (services/Gamer): empty = detects it by itself (the
# hypr-perf-mode of ~/Proyectos/modos being on); 1 = always, 0 = never. To see
# it in a test instance without touching Hyprland. Live:
# `./run.sh ipc call gamer mode on|off|auto`.
export SHELL_GAMER="${SHELL_GAMER:-}"
# Who gets pinged for the pill reading in gamer mode (provisional: Ferox
# decides).
export SHELL_GAMER_PING="${SHELL_GAMER_PING:-1.1.1.1}"
# Folder where MangoHud leaves the log the pill fps come from in gamer mode: the
# same as the `output_folder` of gamer/MangoHud.conf. A test instance can point
# it elsewhere so as not to read Ferox's game.
export SHELL_GAMER_FPS_DIR="${SHELL_GAMER_FPS_DIR:-/tmp/shell-fps}"

# The machine for the "Server" section of the Disks window (disks/): a Host from
# ~/.ssh/config that can be entered without a password (read with
# `ssh -o BatchMode=yes`). Empty = no column. Set it in ~/.config/shell/env.
# Live, until restart: `./run.sh ipc call disks host NAME`.
export SHELL_DISKS_SERVER="${SHELL_DISKS_SERVER:-${SHELL_DISCOS_SERVIDOR:-}}" # lang-check: no

# Qt's JavaScript garbage collector (QV4). Since Qt 6.8 it marks in 5 ms slices
# (incremental) and the one in Qt 6.12.0 has a bug: an object that changes owner
# in the middle of the cycle is left unmarked and is freed while alive. The
# freed memory gets reused by something else and the process crashes far from
# the cause: SIGSEGV in QObjectWrapper::create when creating a notification
# history entry (2026-11-12 05:06, the QQuickPath property cache already freed
# and overwritten with data from an SSL certificate; dump in coredumpctl) and,
# in Shark's overlay with the same Qt, 24 crashes in 6 h in
# QV4::MarkStack::drain. 0 = each cycle finishes in one go, as before Qt 6.8.
# Remove it only when Qt fixes it (6.12.1+).
# Measured on 2026-11-12 (isolated instance with a stress test, 10 min idle +
# 2 min with 1 notification every 10 s; cycles after startup):
#   QV4_GC_TIMELIMIT=0   4 cycles in 12 min, median pause 195 ms, max 220 ms
#                        (the 4 of >=50 ms: one every ~3 min, freezes the shell)
#   QV4_GC_TIMELIMIT=5   1 cycle in 12 min, 68 ms (in 5 ms slices)
# Under stress (300 s, bursts + reloads every 20 s, 0 and 5 in parallel):
# neither crashed (14 reloads, ~6600 notifications each), so the test does not
# reproduce the crash. With 0 the stutter in normal use breaks the rule (>=50 ms
# more than once every 5 min): the export stays commented out, that is stock Qt,
# until Ferox decides between the stutter and the risk of the Qt bug.

# The binds file read by the shortcut sheet (shortcuts/, `ipc call shortcuts
# toggle`) with overview/shortcuts.py, and watched to reread it. Empty =
# ~/.config/hypr/hyprland.lua. A test instance points it at a copy.
export SHELL_SHORTCUTS_FILE="${SHELL_SHORTCUTS_FILE:-${SHELL_ATAJOS_ARCHIVO:-}}" # lang-check: no
# Each user's own settings for that sheet (examples/shortcuts.toml). Empty =
# ~/.config/shell/shortcuts.toml.
export SHELL_SHORTCUTS_CONFIG="${SHELL_SHORTCUTS_CONFIG:-${SHELL_ATAJOS_CONFIG:-}}" # lang-check: no

# For diagnostics only, no default:
#   QSG_INFO=1   prints the render loop and graphics backend on startup.
#   CLIPHIST_DB_PATH=/tmp/cliphist-prueba/db   the cliphist database used by the
#                clipboard (clipboard/): read by the cliphist processes the
#                shell launches. A test instance points it elsewhere so as not
#                to touch Ferox's history.

if [[ "${1:-}" == checklist ]]; then
    exec "$repo/debug/checklist.sh"
fi

exec qs -p "$repo" "$@"
