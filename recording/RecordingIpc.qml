import QtQuick
import Quickshell
import Quickshell.Io
import qs.capture

// IPC de la grabación de pantalla:
//
//     qs -p /ruta/a/este/repo ipc call grabacion toggle   graba el monitor enfocado, o para
//     ./run.sh ipc call grabacion region     elige un área con el selector de captura y la graba
//                                            (grabando: para, como toggle)
//     ./run.sh ipc call grabacion parar
//     ./run.sh ipc call grabacion en DP-2    graba ese monitor
//     ./run.sh ipc call grabacion audio      prende o apaga el audio del sistema
//                                            (desde la próxima grabación)
//     ./run.sh ipc call grabacion status
Scope {
    id: root

    // El selector de captura/ (shell.qml): elige el área y avisa con
    // areaPicked cuando su capa ya se fue, así no sale en el video.
    required property Capture capture

    Connections {
        target: root.capture

        function onAreaPicked(r: rect) {
            Recording.startRegion(r);
        }
    }

    IpcHandler {
        target: "grabacion"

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
        function parar(): string {
            Recording.stop();
            return Recording.describe();
        }
        function en(screen: string): string {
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
}
