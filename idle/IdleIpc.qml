import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC del apagado de la pantalla (Services.Reposo):
//
//     ./run.sh ipc call idle status   modo (propio o el ausente de presencia),
//                                       espera, si está atenuado o apagada
//
// El modo cafeína (Services.Cafeina), que frena este apagado y el bloqueo
// automático, va en el mismo archivo:
//
//     ./run.sh ipc call caffeine on 30      lo prende por 30 min ("90", "2h", "1.5h"; 0 = hasta apagarlo)
//     ./run.sh ipc call caffeine off
//     ./run.sh ipc call caffeine toggle     prende con la última duración, o apaga
//     ./run.sh ipc call caffeine status
//
// Los minutos y el atenuar se cambian con
//     ./run.sh ipc call settings setting screenOffMinutes 10
//     ./run.sh ipc call settings setting screenDim true
Scope {
    IpcHandler {
        id: mainIpc
        target: "idle"

        function status(): string {
            return Services.Idle.describe();
        }
    }
    IpcHandler {
        id: caffeineIpc
        target: "caffeine"

        function on(duration: string): string {
            const min = Services.Caffeine.parse(duration);
            if (min === null || !Services.Caffeine.start(min))
                return "caffeine on <minutes>|<N>h (0 = until turned off, max 1440 min)";
            return Services.Caffeine.describe();
        }
        function off(): string {
            Services.Caffeine.stop();
            return Services.Caffeine.describe();
        }
        function toggle(): string {
            Services.Caffeine.toggle();
            return Services.Caffeine.describe();
        }
        function status(): string {
            return Services.Caffeine.describe();
        }
    }
    // lang-check: legacy-start
    // Nombres de antes del renombre.
    IpcHandler {
        target: "reposo"

        function status(): string {
            return mainIpc.status();
        }
    }

    IpcHandler {
        target: "cafeina"

        function on(duration: string): string {
            return caffeineIpc.on(duration);
        }
        function off(): string {
            return caffeineIpc.off();
        }
        function toggle(): string {
            return caffeineIpc.toggle();
        }
        function status(): string {
            return caffeineIpc.status();
        }
    }
    // lang-check: legacy-end
}
