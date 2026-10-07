import QtQuick
import Quickshell
import Quickshell.Io
import qs.captura

// IPC de la grabación de pantalla:
//
//     qs -p ~/Proyectos/shell ipc call grabacion toggle   graba el monitor enfocado, o para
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
    required property Captura captura

    Connections {
        target: root.captura

        function onAreaPicked(r: rect) {
            Grabacion.startRegion(r);
        }
    }

    IpcHandler {
        target: "grabacion"

        function toggle(): string {
            Grabacion.toggle();
            return Grabacion.describe();
        }
        function region(): string {
            if (Grabacion.busy)
                Grabacion.stop();
            else
                root.captura.pickForRecording();
            return Grabacion.describe();
        }
        function parar(): string {
            Grabacion.stop();
            return Grabacion.describe();
        }
        function en(screen: string): string {
            Grabacion.startMonitor(screen);
            return Grabacion.describe();
        }
        function audio(): string {
            Grabacion.audio = !Grabacion.audio;
            return Grabacion.describe();
        }
        function status(): string {
            return Grabacion.describe();
        }
    }
}
