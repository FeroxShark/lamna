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
    Component.onCompleted: Services.Pantalla.describe()

    IpcHandler {
        target: "configuracion"

        function toggle(): string {
            Configuracion.toggle("");
            return Configuracion.describe();
        }
        function abrir(): string {
            Configuracion.show("");
            return Configuracion.describe();
        }
        function en(screen: string): string {
            Configuracion.hide();
            Configuracion.show(screen);
            return Configuracion.describe();
        }
        function cerrar(): string {
            Configuracion.hide();
            return Configuracion.describe();
        }
        function seccion(name: string): string {
            if (!Configuracion.go(name))
                return `no hay sección ${name} (${Configuracion.sections.map(s => s.id).join(", ")})`;
            return Configuracion.describe();
        }
        // La pastilla que se edita en Barra: principal o laterales.
        function perfil(name: string): string {
            if (Services.Ajustes.barProfiles.indexOf(name) < 0)
                return `no hay perfil ${name} (${Services.Ajustes.barProfiles.join(", ")})`;
            Configuracion.barProfile = name;
            return Configuracion.describe();
        }
        // Para probar sin mouse: baja (o sube, con negativo) `delta` px la lista de la sección activa por el objetivo de ScrollSuave.
        function rueda(delta: real): string {
            Configuracion.wheelRequested(delta);
            return `rueda ${delta}`;
        }
        function status(): string {
            return `${Configuracion.describe()}\n${Services.Inicio.describe()}\n${Services.Ajustes.describe()}`;
        }
        function inicio(): string {
            return Services.Inicio.list();
        }
        function unidad(unit: string, on: bool): string {
            Services.Inicio.setEnabled(unit, on);
            return Services.Inicio.describe();
        }
        function releer(): string {
            Services.Inicio.refresh();
            return Services.Inicio.describe();
        }
        function acento(hex: string): string {
            Services.Ajustes.setAccent(hex);
            return Services.Ajustes.describe();
        }
        function pastilla(name: string, on: bool): string {
            Services.Ajustes.setPill(name, on);
            return Services.Ajustes.describe();
        }
        function comportamiento(name: string, on: bool): string {
            Services.Ajustes.setBehavior(name, on);
            return Services.Ajustes.describe();
        }
        // `value`: true | false o un entero, según el ajuste.
        function ajuste(name: string, value: string): string {
            const v = value === "true" ? true : value === "false" ? false : /^-?\d+$/.test(value) ? parseInt(value) : value;
            Services.Ajustes.setSetting(name, v);
            return Services.Ajustes.describe();
        }
        function ausente(value: string): string {
            if (value !== "" && !Services.Presencia.setAusente(/^-?\d+$/.test(value) ? parseInt(value) : -1))
                return `error: ${Services.Presencia.lastError}`;
            return `ausente_min=${Services.Presencia.ausenteMin} archivo=${Services.Presencia.path}`;
        }
        // El idioma de la interfaz: en | es.
        function idioma(code: string): string {
            Services.Ajustes.setLanguage(code);
            return Services.Ajustes.describe();
        }
        function ajustes(): string {
            return Services.Ajustes.describe();
        }
        function sistema(): string {
            return Services.Sistema.describe();
        }
        // Luz nocturna y escala de grises (services/Pantalla).
        function pantalla(): string {
            return Services.Pantalla.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            Configuracion.spamTest(perSecond, seconds);
            return Configuracion.describe();
        }
    }
}
