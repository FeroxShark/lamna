import Quickshell
import Quickshell.Io
import qs.services as Services

// IPC del apagado de la pantalla (Services.Reposo):
//
//     ./run.sh ipc call reposo status   modo (propio o el ausente de presencia),
//                                       espera, si está atenuado o apagada
//
// El modo cafeína (Services.Cafeina), que frena este apagado y el bloqueo
// automático, va en el mismo archivo:
//
//     ./run.sh ipc call cafeina on 30      lo prende por 30 min ("90", "2h", "1.5h"; 0 = hasta apagarlo)
//     ./run.sh ipc call cafeina off
//     ./run.sh ipc call cafeina toggle     prende con la última duración, o apaga
//     ./run.sh ipc call cafeina status
//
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
    IpcHandler {
        target: "cafeina"

        function on(tiempo: string): string {
            const min = Services.Cafeina.parsear(tiempo);
            if (min === null || !Services.Cafeina.activar(min))
                return "cafeina on <minutos>|<N>h (0 = hasta apagarla, máximo 1440 min)";
            return Services.Cafeina.describe();
        }
        function off(): string {
            Services.Cafeina.apagar();
            return Services.Cafeina.describe();
        }
        function toggle(): string {
            Services.Cafeina.alternar();
            return Services.Cafeina.describe();
        }
        function status(): string {
            return Services.Cafeina.describe();
        }
    }
}
