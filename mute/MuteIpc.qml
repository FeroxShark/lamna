import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC for the mute overlay:
//
//     ./run.sh ipc call micmute status   whether it's muted, and from which of the two sides
Scope {
    IpcHandler {
        target: "micmute"

        function status(): string {
            return Services.MicMute.describe();
        }
    }
}
