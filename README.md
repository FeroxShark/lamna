# Lamna

A desktop shell for Hyprland, written in QML on top of
[Quickshell](https://quickshell.org). It is a personal setup published as is:
the interface text and the code comments are in Spanish.

## What's in it

- **Pill bar** on every monitor: clock, workspaces, tray, volume and power,
  with a calendar popup (weather, timer), battery levels and a gaming mode
  that shows FPS, GPU, CPU, RAM and ping.
- **Launcher** with app search, files and emojis.
- **Notifications** (server, history, do not disturb).
- **Lock screen** with PAM and auto-lock, screen dimming and a caffeine mode.
- **Clipboard history**, **color picker**, **screenshots** (including reading
  the text on screen) and **screen recording**.
- **Audio mixer**, volume and microphone-mute overlays.
- **Wallpapers**, still or video, with a picker.
- **Workspace overview**, keyboard shortcut sheet, power menu, cursor effects.
- **Settings window**, a **Disks** window and a **photo and video viewer**.
- A liquid glass material usable from other Quickshell configs (`vidrio/`),
  and an SDDM theme that matches the lock screen (`sddm/`).

## Requirements

- Hyprland with a Lua configuration (`hyprland.lua`), Quickshell, Qt 6
  (declarative, Wayland, multimedia, shader tools), Python 3 and uwsm.
- PipeWire with WirePlumber.
- Fonts: Inter, Material Symbols Rounded and JetBrains Mono Nerd.
- External programs: `grim`, `slurp`, `wl-clipboard`, `cliphist`,
  `hyprpicker`, `imagemagick`, `tesseract`, `ffmpeg`, `mpvpaper`, `socat`,
  `gpu-screen-recorder`, `curl` and a few more.

It is developed on an Arch-based system. The package list is in
`proyecto.toml`, and `dependencias.sh` checks the programs:

```sh
./dependencias.sh            # missing programs (program, package, what for)
./dependencias.sh --pacman   # the command that installs them
```

Optional: `nvidia-smi` and MangoHud (gaming mode), `headsetcontrol` (headset
battery), `ssh` (remote disks).

## Install

Clone the repository where you want it to stay, then:

```sh
./instalar.sh --mirar   # show what it would do
./instalar.sh           # links, the systemd user unit, a small C helper
```

It generates and enables `shell.service` with the path of your clone, and
links the `shell-discos` and `visor` commands. It also links
`~/.config/MangoHud/MangoHud.conf` (an existing file is renamed, not deleted).
Run it again if you move the clone.

It does not install packages, the SDDM theme (`sddm/instalar.sh` prints the
commands) or touch your Hyprland config. To try the shell without installing:

```sh
./run.sh
```

### Hyprland binds

Add the ones you want to `hyprland.lua`. Each action is an IPC call:

```sh
qs -p /path/to/lamna ipc call launcher toggle
qs -p /path/to/lamna ipc call configuracion toggle      # settings
qs -p /path/to/lamna ipc call portapapeles alternar     # clipboard
qs -p /path/to/lamna ipc call notifs panel
qs -p /path/to/lamna ipc call captura iniciar           # screenshot
qs -p /path/to/lamna ipc call grabacion toggle          # recording
qs -p /path/to/lamna ipc call colorpicker pick
qs -p /path/to/lamna ipc call fondos toggle             # wallpapers
qs -p /path/to/lamna ipc call bloqueo bloquear          # lock
qs -p /path/to/lamna ipc call power toggle
```

For blur behind the glass, add a layer rule with blur for the namespaces
matching `^shell-.*$`. To peek at the bar while holding Super:

```lua
hl.bind("Super_L", hl.dsp.global("shell:asomar"), { ignore_mods = true, non_consuming = true, transparent = true })
```

## Configuration

Most settings are in the settings window. What is specific to your machine
goes outside the repository, and all of it is optional:

| File | Example | What for |
|---|---|---|
| `~/.config/shell/entorno` | `ejemplos/entorno` | Weather location, main monitor, a server for the Disks window, login screen monitor |
| `~/.config/shell/atajos.toml` | `ejemplos/atajos.toml` | Names and icons for your own binds in the shortcut sheet |

`run.sh` documents every environment variable.

## License

GPL-3.0-or-later, see [LICENSE](LICENSE) and [NOTICE](NOTICE). Copyright (C) 2026 Ferox
(FeroxShark).

There is one additional term under section 7(b): anyone who conveys this
program or a work based on it must keep this attribution, in the work's README
or main documentation and in its "About" screen or other Appropriate Legal
Notices if it has one:

> Based on Lamna by Ferox (FeroxShark), https://github.com/FeroxShark/lamna

Third-party material and its licenses are listed in
[THIRD_PARTY.md](THIRD_PARTY.md).
