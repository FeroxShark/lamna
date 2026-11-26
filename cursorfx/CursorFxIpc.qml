import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC del efecto del cursor entre monitores:
//
//     ./run.sh ipc call cursorfx probar [monitor]   dispara el efecto (sin monitor, en el enfocado)
//     ./run.sh ipc call cursorfx status             modo, color, intensidad, tamaño, duración y el último cruce
//     ./run.sh ipc call cursorfx modo costura       costura | membrana | mixto | onda | apagado
//     ./run.sh ipc call cursorfx color acento       blanco | acento | #rrggbb
//     ./run.sh ipc call cursorfx intensidad 70      0 a 100
//     ./run.sh ipc call cursorfx tamano 50          0 a 100
//     ./run.sh ipc call cursorfx duracion 100       50 a 300 (% de la duración de hoy)
Scope {
    IpcHandler {
        target: "cursorfx"

        function probar(monitor: string): string {
            const name = monitor || Services.CursorFx.focusedName();
            return Services.CursorFx.test(name) ? `probado en ${name}` : "apagado (modo Apagado o modo gamer)";
        }
        function status(): string {
            return Services.CursorFx.describe();
        }
        function modo(mode: string): string {
            return Services.Settings.setCursorMode(mode) ? "ok" : Services.Settings.lastError;
        }
        function color(color: string): string {
            return Services.Settings.setCursorColor(color) ? "ok" : Services.Settings.lastError;
        }
        function intensidad(value: int): string {
            return Services.Settings.setCursorIntensity(value) ? "ok" : Services.Settings.lastError;
        }
        function tamano(value: int): string {
            return Services.Settings.setCursorSize(value) ? "ok" : Services.Settings.lastError;
        }
        function duracion(value: int): string {
            return Services.Settings.setCursorDuration(value) ? "ok" : Services.Settings.lastError;
        }
    }
}
