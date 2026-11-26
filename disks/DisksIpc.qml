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
            Disks.toggle();
            return Disks.describe();
        }
        function open(): string {
            Disks.show();
            return Disks.describe();
        }
        function close(): string {
            Disks.hide();
            return Disks.describe();
        }
        function refrescar(): string {
            Services.Disks.refresh();
            return Services.Disks.describe();
        }
        function host(name: string): string {
            Services.Disks.host = name;
            Services.Disks.refreshRemote();
            return Services.Disks.describe();
        }
        function status(): string {
            return `${Disks.describe()} ventana=${Services.Windows.own(I18n.tr("Disks")) || "-"} ${Services.Disks.describe()}`;
        }
    }
}
