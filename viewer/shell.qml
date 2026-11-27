//@ pragma AppId visor-ferox
// Ferox's photo and video viewer. It is a separate Quickshell config (not a
// shell layer): `qs -p viewer/`, launched by the `viewer` script. It reuses the
// shell's theme/, motion/ and ui/ through symlinks (docs/visor.md).
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.i18n
import qs.theme

ShellRoot {
    // The accent Ferox picked in the shell's Settings.
    readonly property string _cfgDir: (Quickshell.env("XDG_CONFIG_HOME") || (Viewer.home + "/.config")) + "/shell"
    property bool _legacySettingsTried: false
    function _applySettings(text: string) {
        try {
            const settings = JSON.parse(text);
            if (settings.accent)
                Theme.accent = settings.accent;
            // lang-check: legacy-start
            const langEnv = Quickshell.env("SHELL_LANGUAGE") || Quickshell.env("SHELL_IDIOMA");
            const langVal = settings.language ?? settings.idioma;
            // lang-check: legacy-end
            if (!langEnv && I18n.languages.indexOf(langVal) >= 0)
                I18n.lang = langVal;
        } catch (e) {
            console.warn("visor: settings unreadable:", e); // i18n: no
        }
    }
    FileView {
        path: _cfgDir + "/settings.json"
        printErrors: false
        onLoaded: _applySettings(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound && !_legacySettingsTried) {
                _legacySettingsTried = true;
                legacySettingsFile.path = _cfgDir + "/ajustes.json"; // lang-check: no
            }
        }
    }
    FileView {
        id: legacySettingsFile
        path: ""
        printErrors: false
        onLoaded: {
            if (path !== "")
                _applySettings(text());
        }
    }

    ViewerWindow {}

    // A single window: `viewer FILE` with a viewer already open passes the file
    // through here instead of opening another (like VLC) and brings it to front.
    IpcHandler {
        id: mainIpc
        target: "instance"

        function open(path: string): void {
            Viewer.open(path);
            Hyprland.dispatch(`hl.dsp.focus({ window = "pid:${Quickshell.processId}" })`); // i18n: no
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "instancia"

        function abrir(path: string): void { mainIpc.open(path); }
    }
    // lang-check: legacy-end
}
