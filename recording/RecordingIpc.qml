import QtQuick
import Quickshell
import Quickshell.Io
import qs.capture

// Screen recording IPC:
//
//     qs -p /path/to/this/repo ipc call recording toggle   records the focused monitor, or stops
//     ./run.sh ipc call recording region     picks an area with the capture selector and records it
//                                            (while recording: stops, like toggle)
//     ./run.sh ipc call recording stop
//     ./run.sh ipc call recording at DP-2    records that monitor
//     ./run.sh ipc call recording audio      turns the system audio on or off
//                                            (from the next recording)
//     ./run.sh ipc call recording status
Scope {
    id: root

    // The screenshot selector in capture/ (shell.qml): it picks the area and reports
    // with areaPicked once its layer is gone, so it does not show in the video.
    required property Capture capture

    Connections {
        target: root.capture

        function onAreaPicked(r: rect) {
            Recording.startRegion(r);
        }
    }

    IpcHandler {
        id: mainIpc
        target: "recording"

        function toggle(): string {
            Recording.toggle();
            return Recording.describe();
        }
        function region(): string {
            if (Recording.busy)
                Recording.stop();
            else
                root.capture.pickForRecording();
            return Recording.describe();
        }
        function stop(): string {
            Recording.stop();
            return Recording.describe();
        }
        function at(screen: string): string {
            Recording.startMonitor(screen);
            return Recording.describe();
        }
        function audio(): string {
            Recording.audio = !Recording.audio;
            return Recording.describe();
        }
        function status(): string {
            return Recording.describe();
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "grabacion"

        function toggle(): string { return mainIpc.toggle(); }
        function region(): string { return mainIpc.region(); }
        function parar(): string { return mainIpc.stop(); }
        function en(screen: string): string { return mainIpc.at(screen); }
        function audio(): string { return mainIpc.audio(); }
        function status(): string { return mainIpc.status(); }
    }
    // lang-check: legacy-end
}
