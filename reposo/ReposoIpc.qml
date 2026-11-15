import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC del apagado de la pantalla (Services.Reposo):
//
//     ./run.sh ipc call reposo status   modo (propio o el ausente de presencia),
//                                       espera, si está atenuado o apagada
// Los minutos y el atenuar se cambian con
//     ./run.sh ipc call configuracion ajuste pantallaMinutos 10
//     ./run.sh ipc call configuracion ajuste pantallaAtenuar true
Scope {
    IpcHandler {
        target: "reposo"

        function status(): string {
            return Services.Reposo.describe();
        }
    }
}
