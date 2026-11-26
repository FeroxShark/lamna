import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC for the screen-off timer (Services.Idle):
//
//     ./run.sh ipc call idle status   mode (own, or away from presence),
//                                       wait, dimmed or off
//
// Caffeine mode (Services.Caffeine), which holds off this screen-off and the
// automatic lock, lives in the same file:
//
//     ./run.sh ipc call caffeine on 30      turns it on for 30 min ("90", "2h", "1.5h"; 0 = until turned off)
//     ./run.sh ipc call caffeine off
//     ./run.sh ipc call caffeine toggle     turns it on with the last duration, or turns it off
//     ./run.sh ipc call caffeine status
//
// Minutes and dimming are changed with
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
    // Names from before the rename.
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
