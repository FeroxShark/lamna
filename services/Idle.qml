pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Apagado de la pantalla sin uso (Ferox 2026-11-15, Configuración → Pantalla
// y energía), según la máquina:
//
// - Con presencia (hay ~/.config/presencia/config: la PC) lo cumple su modo
//   ausente: presencia llama a idle-mode, que apaga las pantallas, libera la
//   GPU y oscurece 5 min antes (el velo del panel de modos). El ajuste es su
//   `ausente_min` (Services.Presencia) y el shell no apaga nada.
// - Sin presencia (la notebook) lo hace el shell, en lugar de hypridle: a
//   `pantallaMinutos` sin input, dpms off en todas las pantallas, y el primer
//   input las prende. Con `pantallaAtenuar`, un minuto antes (la mitad del
//   plazo si es más corto) se oscurecen (reposo/AtenuarWindow) y cualquier
//   input lo saca. Los IdleMonitor respetan los inhibidores: la regla
//   inhibir-idle-fullscreen de hyprland.lua y el idle-inhibit de los
//   reproductores. Un cambio en la Configuración vale al toque.
//
// Nunca suspende ni bloquea (el bloqueo automático es aparte, bloqueo/).
// El modo cafeína (Services.Cafeina) lo frena mientras esté prendido.
//
//     Reposo.propio      el shell apaga la pantalla (no hay presencia)
//     Reposo.segundos    a cuántos segundos sin uso; 0 = nunca
//     Reposo.atenuado    el velo está puesto
//     Reposo.apagada     el shell apagó las pantallas
//     Reposo.describe()
//
// SHELL_REPOSO, SHELL_REPOSO_SEG y SHELL_REPOSO_DRY: en run.sh.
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
    // Cuánto antes de apagar se oscurece: un minuto, o la mitad del plazo.
    readonly property int lead: Math.min(60, Math.floor(seconds / 2))
    // Con el modo cafeína prendido (Services.Cafeina) no cuenta.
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
        // Si se apaga el ajuste con la pantalla apagada, que vuelva.
        onEnabledChanged: if (!enabled && root.screenOff) root._dpms(true)
    }

    function _dpms(on: bool) {
        screenOff = !on;
        if (!on)
            offCount += 1;
        // Con hyprland.lua, `hyprctl dispatch` evalúa Lua: `dispatch dpms
        // off` (la sintaxis vieja) falla.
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
