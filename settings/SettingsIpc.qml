import QtQuick
import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC de la Configuración. Lo llama el bind de Super+I:
//
//     qs -p /ruta/a/este/repo ipc call configuracion toggle    en el monitor enfocado
//     ./run.sh ipc call configuracion abrir | cerrar
//     ./run.sh ipc call configuracion en DP-2                  abre en ese monitor
//     ./run.sh ipc call configuracion seccion colores          inicio | colores | barra | comportamiento | pantalla | sistema
//     ./run.sh ipc call configuracion perfil laterales          la pastilla que se edita en Barra
//     ./run.sh ipc call configuracion status
//
// Lo mismo que los clicks, para probar sin mouse:
//
//     ./run.sh ipc call configuracion inicio                   la lista, con su estado
//     ./run.sh ipc call configuracion unidad prueba.service false
//     ./run.sh ipc call configuracion acento "#8fb5f0"         "" = el por defecto
//     ./run.sh ipc call configuracion pastilla bandeja false
//     ./run.sh ipc call configuracion comportamiento superPeek false
//     ./run.sh ipc call configuracion ajuste glance false      los de la sección Comportamiento
//     ./run.sh ipc call configuracion ajuste autolockMinutes 15
//     ./run.sh ipc call configuracion ausente 60               el modo ausente de presencia (5 a 240)
//     ./run.sh ipc call configuracion ajustes
//     ./run.sh ipc call configuracion sistema                  la ficha del equipo
//     ./run.sh ipc call configuracion pantalla                 luz nocturna y grises (ajuste nightLight true, nightIntensity 60, grayscale…)
//     ./run.sh ipc call configuracion spam 10 3                10 toggles por segundo, 3 s
Scope {
    // La luz nocturna y los grises tienen que aplicarse al arrancar, aunque
    // nadie abra la Configuración (services/Pantalla).
    Component.onCompleted: Services.Display.describe()

    IpcHandler {
        target: "configuracion"

        function toggle(): string {
            SettingsPanel.toggle("");
            return SettingsPanel.describe();
        }
        function abrir(): string {
            SettingsPanel.show("");
            return SettingsPanel.describe();
        }
        function en(screen: string): string {
            SettingsPanel.hide();
            SettingsPanel.show(screen);
            return SettingsPanel.describe();
        }
        function cerrar(): string {
            SettingsPanel.hide();
            return SettingsPanel.describe();
        }
        function seccion(name: string): string {
            if (!SettingsPanel.go(name))
                return `no hay sección ${name} (${SettingsPanel.sections.map(s => s.id).join(", ")})`;
            return SettingsPanel.describe();
        }
        // La pastilla que se edita en Barra: principal o laterales.
        function perfil(name: string): string {
            name = Services.Settings.normProfile(name);
            if (Services.Settings.barProfiles.indexOf(name) < 0)
                return `no hay perfil ${name} (${Services.Settings.barProfiles.join(", ")})`;
            SettingsPanel.barProfile = name;
            return SettingsPanel.describe();
        }
        // Para probar sin mouse: baja (o sube, con negativo) `delta` px la lista de la sección activa por el objetivo de ScrollSuave.
        function rueda(delta: real): string {
            SettingsPanel.wheelRequested(delta);
            return `rueda ${delta}`;
        }
        function status(): string {
            return `${SettingsPanel.describe()}\n${Services.Autostart.describe()}\n${Services.Settings.describe()}`;
        }
        function inicio(): string {
            return Services.Autostart.list();
        }
        function unidad(unit: string, on: bool): string {
            Services.Autostart.setEnabled(unit, on);
            return Services.Autostart.describe();
        }
        function releer(): string {
            Services.Autostart.refresh();
            return Services.Autostart.describe();
        }
        function acento(hex: string): string {
            Services.Settings.setAccent(hex);
            return Services.Settings.describe();
        }
        function pastilla(name: string, on: bool): string {
            Services.Settings.setPill(name, on);
            return Services.Settings.describe();
        }
        function comportamiento(name: string, on: bool): string {
            Services.Settings.setBehavior(name, on);
            return Services.Settings.describe();
        }
        // `value`: true | false o un entero, según el ajuste.
        function ajuste(name: string, value: string): string {
            const v = value === "true" ? true : value === "false" ? false : /^-?\d+$/.test(value) ? parseInt(value) : value;
            Services.Settings.setSetting(name, v);
            return Services.Settings.describe();
        }
        function ausente(value: string): string {
            if (value !== "" && !Services.Presence.setAway(/^-?\d+$/.test(value) ? parseInt(value) : -1))
                return `error: ${Services.Presence.lastError}`;
            return `ausente_min=${Services.Presence.awayMin} archivo=${Services.Presence.path}`;
        }
        // El idioma de la interfaz: en | es.
        function idioma(code: string): string {
            Services.Settings.setLanguage(code);
            return Services.Settings.describe();
        }
        function ajustes(): string {
            return Services.Settings.describe();
        }
        function sistema(): string {
            return Services.System.describe();
        }
        // Luz nocturna y escala de grises (services/Pantalla).
        function pantalla(): string {
            return Services.Display.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            SettingsPanel.spamTest(perSecond, seconds);
            return SettingsPanel.describe();
        }
    }
}
