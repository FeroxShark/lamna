import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n
import qs.services as Services

// IPC de la ventana Discos (lo que llama `shell-discos` y la entrada "Discos"
// del lanzador):
//
//     qs -p /ruta/a/este/repo ipc call discos open   abre y relee; abierta, la enfoca
//     ./run.sh ipc call discos toggle | close        toggle cierra solo si estaba enfocada
//     ./run.sh ipc call discos refrescar             relee esta PC y el servidor
//     ./run.sh ipc call discos status                estado de la ventana y los discos leídos
//
// Para probar la línea de "no contesta" sin tocar el servidor:
//
//     ./run.sh ipc call discos host NOMBRE           consulta a otro equipo (hasta reiniciar)
Scope {
    IpcHandler {
        target: "discos"

        function toggle(): string {
            Discos.toggle();
            return Discos.describe();
        }
        function open(): string {
            Discos.show();
            return Discos.describe();
        }
        function close(): string {
            Discos.hide();
            return Discos.describe();
        }
        function refrescar(): string {
            Services.Discos.refresh();
            return Services.Discos.describe();
        }
        function host(name: string): string {
            Services.Discos.host = name;
            Services.Discos.refreshRemote();
            return Services.Discos.describe();
        }
        function status(): string {
            return `${Discos.describe()} ventana=${Services.Ventanas.own(I18n.tr("Disks")) || "-"} ${Services.Discos.describe()}`;
        }
    }
}
