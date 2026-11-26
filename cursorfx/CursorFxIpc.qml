import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC for the cursor effect between monitors:
//
//     ./run.sh ipc call cursorfx test [monitor]     fires the effect (without a monitor, on the focused one)
//     ./run.sh ipc call cursorfx status             mode, color, intensity, size, duration and the last crossing
//     ./run.sh ipc call cursorfx mode seam          seam | membrane | mixed | ripple | off
//     ./run.sh ipc call cursorfx color accent       white | accent | #rrggbb
//     ./run.sh ipc call cursorfx intensity 70       0 to 100
//     ./run.sh ipc call cursorfx size 50            0 to 100
//     ./run.sh ipc call cursorfx duration 100       50 to 300 (% of the current duration)
Scope {
    IpcHandler {
        target: "cursorfx"

        function test(monitor: string): string {
            const name = monitor || Services.CursorFx.focusedName();
            return Services.CursorFx.test(name) ? `tested on ${name}` : "off (Off mode or gamer mode)"; // i18n: no
        }
        function status(): string {
            return Services.CursorFx.describe();
        }
        function mode(value: string): string {
            return Services.Settings.setCursorMode(value) ? "ok" : Services.Settings.lastError;
        }
        function color(value: string): string {
            return Services.Settings.setCursorColor(value) ? "ok" : Services.Settings.lastError;
        }
        function intensity(value: int): string {
            return Services.Settings.setCursorIntensity(value) ? "ok" : Services.Settings.lastError;
        }
        function size(value: int): string {
            return Services.Settings.setCursorSize(value) ? "ok" : Services.Settings.lastError;
        }
        function duration(value: int): string {
            return Services.Settings.setCursorDuration(value) ? "ok" : Services.Settings.lastError;
        }
        // lang-check: legacy-start
        function probar(monitor: string): string { return test(monitor); }
        function modo(value: string): string { return mode(value); }
        function intensidad(value: int): string { return intensity(value); }
        function tamano(value: int): string { return size(value); }
        function duracion(value: int): string { return duration(value); }
        // lang-check: legacy-end
    }
}
