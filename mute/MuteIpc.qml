import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC del overlay de mute:
//
//     ./run.sh ipc call micmute status   si está muteado y de cuál de los dos lados
Scope {
    IpcHandler {
        target: "micmute"

        function status(): string {
            return Services.MicMute.describe();
        }
    }
}
