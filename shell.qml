//@ pragma AppId shell-mixer
// The process app id is the class of the shell's normal windows (the mixer
// one, mixer/MixerWindow, and the Disks one, disks/DisksWindow): Quickshell
// has no per-window app id.
import QtQuick
import Quickshell
import qs.debug
import qs.bar
import qs.capture
import qs.launcher
import qs.power
import qs.mixer
import qs.disks
import qs.wallpaper
import qs.clipboard
import qs.lock
import qs.colorpicker
import qs.recording
import qs.notifs
import qs.mute
import qs.idle
import qs.cursorfx
import qs.overview
import qs.shortcuts
import qs.settings
import qs.services as Services

// Shell root. Launched with ./run.sh, which sets the environment variables.
ShellRoot {
    id: root

    // Main monitor: the shell lives here (CLAUDE.md §3). The one from
    // Settings (Bar) wins if it is connected; otherwise, the one from run.sh
    // (Services.Settings.mainScreenName).
    readonly property ShellScreen mainScreen: Quickshell.screens.find(s => s.name === Services.Settings.mainScreenName) ?? Quickshell.screens[0]
    // Notifications: on the main one, unless Settings (Behavior) picks
    // another connected monitor.
    readonly property string notifOutput: Services.Settings.notifOutput
    readonly property ShellScreen notifScreen: Quickshell.screens.find(s => s.name === notifOutput) ?? mainScreen
    // External programs that are missing (dependencies.sh): checked on
    // startup, with a notification. Naming it here creates it.
    readonly property bool dependenciesChecked: Services.Dependencies.checked

    DebugOverlay {
        id: debugOverlay

        screen: root.mainScreen
    }

    MotionLab {
        screen: root.mainScreen
        overlay: debugOverlay
    }

    FontLab {
        screen: root.mainScreen
        overlay: debugOverlay
    }

    // Phase 3: mockups of the always-visible element (SHELL_BAR_VARIANT).
    Bars {
        id: barHost

        screen: root.mainScreen
    }

    // Split pill proposals (SHELL_PROPOSAL, ipc call proposal): off by
    // default, they do not change the real pill. Turning one on turns off
    // the chosen mockup.
    Proposals {
        screen: root.mainScreen
        onActivated: barHost.variant = ""
    }

    // Phase 4: screenshot selector (ipc call capture start).
    Capture {
        id: captureSelector
    }

    // Screen recording (ipc call recording toggle | region | stop):
    // gpu-screen-recorder; the capture selector picks the region.
    RecordingIpc {
        capture: captureSelector
    }

    // Launcher (ipc call launcher toggle) and power menu (ipc call power
    // toggle): the views live in each monitor's A bar pill; only the IPC
    // is here.
    LauncherIpc {}
    PowerIpc {}

    // Mixer (ipc call mixer toggle): a normal window (class shell-mixer),
    // instantiated hidden from startup.
    MixerWindow {}
    MixerIpc {}

    // Disks (ipc call disks open, the shell-disks command): another normal
    // window, to see which disks and USB drives are connected.
    DisksWindow {}
    DisksIpc {}

    // Wallpaper (SHELL_WALLPAPER=1: one background layer per monitor,
    // wallpaper/WallpaperWindow) and its picker (ipc call wallpapers toggle:
    // one layer per monitor, mapped from startup, opens on the focused one).
    Variants {
        model: Wallpaper.enabled ? Quickshell.screens : []

        WallpaperWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens

        WallpaperPickerWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    WallpaperIpc {}

    // Clipboard history (ipc call clipboard toggle, Super+V): one layer per
    // monitor, mapped from startup, opens on the focused one.
    Variants {
        model: Quickshell.screens

        ClipboardWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    ClipboardIpc {}

    // Shortcut sheet (ipc call shortcuts toggle): searchable list of the
    // hyprland.lua binds, one layer per monitor, mapped from startup.
    Variants {
        model: Quickshell.screens

        ShortcutsWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    ShortcutsIpc {}

    // Color picker (ipc call colorpicker pick): hyprpicker in a separate
    // process, copies the hex and notifies with a swatch.
    ColorPickerIpc {}

    // Notifications (notifs/): the org.freedesktop.Notifications server lives
    // in the Notifs singleton; the cards, in a layer at the top right of the
    // main monitor (or the one Settings says), mapped from startup.
    // IPC: ipc call notifs.
    NotifsWindow {
        screen: root.notifScreen
        topGap: HyprlandGaps.top
        pillBottom: Bar.restBottomOf(root.notifScreen.name)
    }
    NotifsIpc {}
    // Automatic do not disturb (Notifs.autoReason): gamer mode, a fullscreen
    // window on the notification monitor, or recording. Notifications still
    // go to the history; the pill shows it.
    Binding {
        target: Notifs
        property: "autoReason"
        value: Services.Gamer.active ? "gamer" : Services.Clients.fullscreenOn(root.notifScreen.name) ? "fullscreen" : Recording.recording ? "recording" : "" // i18n: no
    }

    // Settings (ipc call settings toggle, Super+I): one layer per monitor,
    // mapped from startup, opens on the focused one.
    Variants {
        model: Quickshell.screens

        SettingsWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    SettingsIpc {}

    // Muted microphone (Services.MicMute: the system one or Discord's, Handy
    // included): the red frame, one overlay layer per monitor with no input,
    // mapped from startup. The drop lives in the pill (bar/BarA).
    // IPC: ipc call micmute status.
    Variants {
        model: Quickshell.screens

        MuteWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    MuteIpc {}

    // Screen off on idle (Services.Idle; Settings → Screen and power): on the
    // machine without presence (the notebook), the veil of "Dim before
    // turning off", one overlay layer per monitor with no input, mapped from
    // startup. IPC: ipc call idle status.
    Variants {
        model: Services.Idle.own ? Quickshell.screens : []

        DimWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    IdleIpc {}

    // Cursor effect when crossing from one monitor to another
    // (Services.CursorFx; mode, color and so on in Settings > Behavior): one
    // overlay layer per monitor, no input. IPC: ipc call cursorfx.
    Variants {
        model: Quickshell.screens

        CursorFxWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    CursorFxIpc {}

    // Workspace view (Super held ~0.5 s or ipc call overview open): one glass
    // strip per monitor hanging from the pill, mapped from startup, opens on
    // the focused one.
    Variants {
        model: Quickshell.screens

        OverviewStrip {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    OverviewIpc {}

    // Lock screen (ipc call lock lock): a WlSessionLock, which creates one
    // surface per monitor only while locked. The demo (ipc call lock demo) is
    // the same UI in a window, with no lock.
    LockSession {}
    LockIpc {}
    LazyLoader {
        active: Lock.demo

        LockDemo {}
    }

    LazyLoader {
        active: Quickshell.env("SHELL_DEMO") === "1"

        PrimitivesDemo {
            screen: root.mainScreen
        }
    }
}
