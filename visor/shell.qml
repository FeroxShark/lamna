//@ pragma AppId visor-ferox
// Visor de fotos y videos de Ferox. Es una config aparte de Quickshell (no una
// capa del shell): `qs -p visor/`, que lanza el script `visor`. Reusa theme/,
// motion/ y ui/ del shell por enlaces simbólicos (docs/visor.md).
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.i18n
import qs.theme

ShellRoot {
    // El acento que eligió Ferox en la Configuración del shell.
    FileView {
        path: Visor.home + "/.config/shell/ajustes.json"
        onLoaded: {
            try {
                const ajustes = JSON.parse(text());
                if (ajustes.accent)
                    Theme.accent = ajustes.accent;
                // El idioma de Configuración → Comportamiento (salvo SHELL_IDIOMA).
                if (!Quickshell.env("SHELL_IDIOMA") && I18n.languages.indexOf(ajustes.idioma) >= 0)
                    I18n.lang = ajustes.idioma;
            } catch (e) {
                console.warn("visor: ajustes.json ilegible:", e);
            }
        }
    }

    VisorWindow {}

    // Una sola ventana: `visor ARCHIVO` con un visor ya abierto le pasa el
    // archivo por acá en vez de abrir otra (como VLC) y la trae al frente.
    IpcHandler {
        target: "instancia"

        function abrir(path: string): void {
            Visor.abrir(path);
            Hyprland.dispatch(`hl.dsp.focus({ window = "pid:${Quickshell.processId}" })`); // i18n: no
        }
    }
}
