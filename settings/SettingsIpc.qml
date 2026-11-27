import QtQuick
import Quickshell
import Quickshell.Io
import qs.services as Services

// Settings IPC. Called by the Super+I bind:
//
//     qs -p /path/to/this/repo ipc call settings toggle   on the focused monitor
//     ./run.sh ipc call settings open | close
//     ./run.sh ipc call settings at DP-2                  opens on that monitor
//     ./run.sh ipc call settings section colors           startup | colors | bar | behavior | display | system
//     ./run.sh ipc call settings profile side             the pill edited in Bar
//     ./run.sh ipc call settings status
//
// The same as the clicks, to test without a mouse:
//
//     ./run.sh ipc call settings startup                  the list, with its state
//     ./run.sh ipc call settings unit test.service false
//     ./run.sh ipc call settings accent "#8fb5f0"         "" = the default
//     ./run.sh ipc call settings pill tray false
//     ./run.sh ipc call settings behavior superPeek false
//     ./run.sh ipc call settings setting glance false     those of the Behavior section
//     ./run.sh ipc call settings setting autolockMinutes 15
//     ./run.sh ipc call settings away 60                  presence's away mode (5 to 240)
//     ./run.sh ipc call settings settings
//     ./run.sh ipc call settings system                   the computer's info sheet
//     ./run.sh ipc call settings display                  night light and grayscale (setting nightLight true, nightIntensity 60, grayscale…)
//     ./run.sh ipc call settings spam 10 3                10 toggles per second, 3 s
Scope {
    // Night light and grayscale have to apply at startup, even if nobody opens
    // Settings (services/Display).
    Component.onCompleted: Services.Display.describe()

    IpcHandler {
        id: mainIpc
        target: "settings"

        function toggle(): string {
            SettingsPanel.toggle("");
            return SettingsPanel.describe();
        }
        function open(): string {
            SettingsPanel.show("");
            return SettingsPanel.describe();
        }
        function at(screen: string): string {
            SettingsPanel.hide();
            SettingsPanel.show(screen);
            return SettingsPanel.describe();
        }
        function close(): string {
            SettingsPanel.hide();
            return SettingsPanel.describe();
        }
        function section(name: string): string {
            // lang-check: legacy-start
            const oldNames = { inicio: "startup", colores: "colors", barra: "bar", comportamiento: "behavior", pantalla: "display", sistema: "system" };
            // El panel todavía nombra así sus secciones.
            const panelIds = { startup: "inicio", colors: "colores", bar: "barra", display: "pantalla", system: "sistema" };
            // lang-check: legacy-end
            const wanted = oldNames[name] ?? name;
            if (!SettingsPanel.go(panelIds[wanted] ?? wanted) && !SettingsPanel.go(wanted))
                return `no section ${name} (${SettingsPanel.sections.map(s => oldNames[s.id] ?? s.id).join(", ")})`;
            return SettingsPanel.describe();
        }
        // The pill edited in Bar: main or side.
        function profile(name: string): string {
            name = Services.Settings.normProfile(name);
            if (Services.Settings.barProfiles.indexOf(name) < 0)
                return `no profile ${name} (${Services.Settings.barProfiles.join(", ")})`;
            SettingsPanel.barProfile = name;
            return SettingsPanel.describe();
        }
        // To test without a mouse: moves the active section's list down (up if negative) by `delta` px through the SmoothScroll target.
        function wheel(delta: real): string {
            SettingsPanel.wheelRequested(delta);
            return `wheel ${delta}`;
        }
        function status(): string {
            return `${SettingsPanel.describe()}\n${Services.Autostart.describe()}\n${Services.Settings.describe()}`;
        }
        function startup(): string {
            return Services.Autostart.list();
        }
        function unit(unit: string, on: bool): string {
            Services.Autostart.setEnabled(unit, on);
            return Services.Autostart.describe();
        }
        function reload(): string {
            Services.Autostart.refresh();
            return Services.Autostart.describe();
        }
        function accent(hex: string): string {
            Services.Settings.setAccent(hex);
            return Services.Settings.describe();
        }
        function pill(name: string, on: bool): string {
            Services.Settings.setPill(name, on);
            return Services.Settings.describe();
        }
        function behavior(name: string, on: bool): string {
            Services.Settings.setBehavior(name, on);
            return Services.Settings.describe();
        }
        // `value`: true | false or an integer, depending on the setting.
        function setting(name: string, value: string): string {
            const v = value === "true" ? true : value === "false" ? false : /^-?\d+$/.test(value) ? parseInt(value) : value;
            Services.Settings.setSetting(name, v);
            return Services.Settings.describe();
        }
        function away(value: string): string {
            if (value !== "" && !Services.Presence.setAway(/^-?\d+$/.test(value) ? parseInt(value) : -1))
                return `error: ${Services.Presence.lastError}`;
            return `awayMin=${Services.Presence.awayMin} file=${Services.Presence.path}`;
        }
        // The interface language: en | es.
        function language(code: string): string {
            Services.Settings.setLanguage(code);
            return Services.Settings.describe();
        }
        function settings(): string {
            return Services.Settings.describe();
        }
        function system(): string {
            return Services.System.describe();
        }
        // Night light and grayscale (services/Display).
        function display(): string {
            return Services.Display.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>";
            SettingsPanel.spamTest(perSecond, seconds);
            return SettingsPanel.describe();
        }
    }
    // lang-check: legacy-start
    // Names from before the rename.
    IpcHandler {
        target: "configuracion"

        function toggle(): string {
            return mainIpc.toggle();
        }
        function abrir(): string {
            return mainIpc.open();
        }
        function en(screen: string): string {
            return mainIpc.at(screen);
        }
        function cerrar(): string {
            return mainIpc.close();
        }
        function seccion(name: string): string {
            return mainIpc.section(name);
        }
        function perfil(name: string): string {
            return mainIpc.profile(name);
        }
        function rueda(delta: real): string {
            return mainIpc.wheel(delta);
        }
        function status(): string {
            return mainIpc.status();
        }
        function inicio(): string {
            return mainIpc.startup();
        }
        function unidad(unit: string, on: bool): string {
            return mainIpc.unit(unit, on);
        }
        function releer(): string {
            return mainIpc.reload();
        }
        function acento(hex: string): string {
            return mainIpc.accent(hex);
        }
        function pastilla(name: string, on: bool): string {
            return mainIpc.pill(name, on);
        }
        function comportamiento(name: string, on: bool): string {
            return mainIpc.behavior(name, on);
        }
        function ajuste(name: string, value: string): string {
            return mainIpc.setting(name, value);
        }
        function ausente(value: string): string {
            return mainIpc.away(value);
        }
        function idioma(code: string): string {
            return mainIpc.language(code);
        }
        function ajustes(): string {
            return mainIpc.settings();
        }
        function sistema(): string {
            return mainIpc.system();
        }
        function pantalla(): string {
            return mainIpc.display();
        }
        function spam(perSecond: real, seconds: real): string {
            return mainIpc.spam(perSecond, seconds);
        }
    }
    // lang-check: legacy-end
}
