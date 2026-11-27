pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Turning the screen off when idle (Ferox 2026-11-15, Settings → Screen and
// power), by machine:
//
// - With presence (there is ~/.config/presencia/config: the PC) its away mode
//   does it: presence calls idle-mode, which turns off the screens, frees the
//   GPU and dims 5 min earlier (the veil of the modes panel). The setting is
//   its `ausente_min` (Services.Presence) and the shell turns nothing off.
// - Without presence (the laptop) the shell does it, in place of hypridle:
//   after `screenOffMinutes` without input, dpms off on all screens, and the
//   first input turns them on. With `screenDim`, one minute earlier (half the
//   timeout if shorter) they dim (idle/DimWindow) and any input removes it.
//   The IdleMonitors respect inhibitors: the inhibir-idle-fullscreen rule of
//   hyprland.lua and the players' idle-inhibit. A change in Settings applies
//   at once.
//
// It never suspends or locks (autolock is separate, lock/). Caffeine mode
// (Services.Caffeine) holds it while it is on.
//
//     Idle.own           the shell turns the screen off (no presence)
//     Idle.seconds       after how many idle seconds; 0 = never
//     Idle.dimmed        the veil is on
//     Idle.screenOff     the shell turned the screens off
//     Idle.describe()
//
// SHELL_IDLE, SHELL_IDLE_SEC and SHELL_IDLE_DRY: in run.sh.
Singleton {
    id: root

    readonly property string _idleEnv: Quickshell.env("SHELL_IDLE") || Quickshell.env("SHELL_REPOSO") || "" // lang-check: no
    // lang-check: legacy-start
    readonly property string forced: ({ propio: "own", ausente: "away" })[_idleEnv] ?? _idleEnv
    // lang-check: legacy-end
    readonly property string _dryEnv: Quickshell.env("SHELL_IDLE_DRY") || Quickshell.env("SHELL_REPOSO_DRY") || "" // lang-check: no
    readonly property bool dry: _dryEnv === "1"
    readonly property bool own: forced === "own" || (forced !== "away" && Presence.loaded && !Presence.exists)

    readonly property string _secEnv: Quickshell.env("SHELL_IDLE_SEC") || Quickshell.env("SHELL_REPOSO_SEG") || "" // lang-check: no
    readonly property int seconds: {
        const sec = parseInt(_secEnv || "0") || 0;
        return sec > 0 ? sec : Settings.setting("screenOffMinutes") * 60;
    }
    readonly property bool dimOn: Settings.setting("screenDim") === true
    // How long before turning off it dims: one minute, or half the timeout.
    readonly property int lead: Math.min(60, Math.floor(seconds / 2))
    // With caffeine mode on (Services.Caffeine) it does not count.
    readonly property bool active: own && seconds > 0 && !Caffeine.active

    readonly property bool dimmed: active && dimOn && dimMonitor.isIdle && !screenOff
    property bool screenOff: false
    property int offCount: 0
    property int dimCount: 0

    IdleMonitor {
        id: dimMonitor
        enabled: root.active && root.dimOn && root.lead > 0
        timeout: Math.max(1, root.seconds - root.lead)
        respectInhibitors: true
        onIsIdleChanged: if (isIdle && enabled) root.dimCount += 1
    }
    IdleMonitor {
        id: offMonitor
        enabled: root.active
        timeout: Math.max(1, root.seconds)
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle && enabled)
                root._dpms(false);
            else if (!isIdle && root.screenOff)
                root._dpms(true);
        }
        // If the setting is turned off with the screen off, bring it back.
        onEnabledChanged: if (!enabled && root.screenOff) root._dpms(true)
    }

    function _dpms(on: bool) {
        screenOff = !on;
        if (!on)
            offCount += 1;
        // With hyprland.lua, `hyprctl dispatch` evaluates Lua: `dispatch dpms
        // off` (the old syntax) fails.
        const arg = `hl.dsp.dpms({ action = "${on ? "on" : "off"}" })`; // i18n: no
        console.log(`idle: turning screens ${on ? "on" : "off"}${dry ? " (SHELL_IDLE_DRY, not run)" : ""}`);
        if (!dry)
            Quickshell.execDetached(["hyprctl", "dispatch", arg]);
    }

    function describe(): string {
        const mode = own ? "own" : Presence.exists ? `away (presence, ${Presence.awayMin} min)` : "undecided"; // i18n: no
        return `mode=${mode}${forced ? " (forced)" : ""} timeout=${seconds} s dim=${dimOn ? `${lead} s before` : "no"} idle=${offMonitor.isIdle} dimmed=${dimmed} screenOff=${screenOff} offCount=${offCount} dimCount=${dimCount}${dry ? " dry" : ""}`; // i18n: no
    }
}
